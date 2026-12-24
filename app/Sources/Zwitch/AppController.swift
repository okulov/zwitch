import Foundation
import Combine
import AppKit
import SwiftUI
import ZwitchCore
import ZwitchKit

/// Main coordinator. @MainActor - all UI state changes only here.
/// The engine and SwitchController live off main; their callbacks hop to main.
@MainActor
final class AppController: ObservableObject {
    /// The only instance - needed by SwiftUI scenes and for showing the onboarding window from code.
    static let shared = AppController()

    @Published var health: EngineHealth = .disabled {
        didSet { syncSelectionObservation() }
    }
    @Published var isRunning = false
    @Published var globeFree = true
    /// NOT @Published: no view reads it, and publishing on every switch redrew the menu bar icon.
    var lastSwitch = "—"
    @Published var layouts: [String] = []      // system-enabled layouts
    @Published var config: ZwitchConfig {
        didSet {
            guard config != oldValue else { return }
            store.save(config)
            if config.language != oldValue.language { settingsWindow?.title = strings.settingsTitle }
            if !config.correctWithDoubleShift { correctionTask?.cancel() }
            if config.showMenuBarIcon != oldValue.showMenuBarIcon ||
                config.correctWithDoubleShift != oldValue.correctWithDoubleShift { syncSelectionObservation() }
            // Only a different trigger needs a new tap. Respect a manual disable.
            if config.trigger != oldValue.trigger {
                if userEnabled { startEngine() } else { refresh() }
            }
        }
    }
    @Published private(set) var currentInputSource: LayoutIndicator?
    @Published private(set) var inputMenuSources: [LayoutIndicator] = []
    var layoutIndicator: LayoutIndicator? { config.showsLayoutIndicator ? currentInputSource : nil }
    /// Version of the new build reported by the updater (nil - no update). The value is set by UpdaterService.
    @Published private(set) var updatePending: String? {
        didSet { syncSelectionObservation() }
    }
    @Published var isTesting = false
    @Published var lastTestedKey = ""
    private var userEnabled = true        // the user did not turn it off manually
    private var observingSelection = false
    private var previousLayoutID: String?
    private let correction = ManualCorrection()
    private var correctionTask: Task<Void, Never>?

    private var engine: EventTapEngine?
    private var switchController: SwitchController?
    private var keyTester: KeyTester?
    private let globe = GlobeKeyManager()
    private let store = ConfigStore()
    private var capsRemapActive = false
    private let remapper = KeyRemapper()   // Caps Lock → F18, lives only while the engine runs with the Caps Lock trigger

    var triggerKind: TriggerKind { config.trigger }
    var strings: Strings { Strings(config.language) }
    /// Single source of truth for "what to show" (tested in PresentationTests).
    var actions: UIActions {
        Presentation.actions(health: health,
                             hasInputMonitoring: Permissions.hasInputMonitoring,
                             hasAccessibility: Permissions.hasAccessibility)
    }
    var isProblem: Bool { Presentation.isProblem(health) }
    var hasAccessibility: Bool { Permissions.hasAccessibility }
    /// Menu bar icon: a user setting, but an engine problem or a pending update brings it back.
    var iconVisible: Bool {
        Presentation.isMenuBarIconVisible(showIcon: config.showMenuBarIcon, health: health,
                                          updatePending: updatePending != nil)
    }

    /// Human-readable layout name (without the code) - for the menu/status.
    func displayName(_ id: String) -> String { InputSourceSwitcher.displayName(for: id) }

    private var wakeTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var onboardingWindow: NSWindow?
    private var onboardingWindowDelegate: WindowCloseDelegate?
    private var settingsWindow: NSWindow?
    private var settingsWindowDelegate: WindowCloseDelegate?
    private var updateResult: NSAlert?
    private var updateResultDelegate: WindowCloseDelegate?
    /// Sparkle lives for the whole process (scheduled checks once a day).
    private var updater: UpdaterService!

    init() {
        self.config = store.load()
        updater = UpdaterService(onPendingChange: { [weak self] version in
            guard let self else { return }
            self.setIfChanged(\.updatePending, version)
            if version == nil { self.restoreAccessoryPolicyIfNoWindows() }
        }, onResult: { [weak self] error, style in
            self?.showUpdateResult(error, style: style)
        })
        // The enabled layout count controls interception even when the icon is hidden.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(enabledSourcesChanged(_:)), name: InputSourceSwitcher.enabledSourcesChanged,
            object: nil, suspensionBehavior: .deliverImmediately)
        applyLayouts()
        refreshGlobe()
        startEngine()
        syncSelectionObservation()
        observeWake()
        startPolling()
        // First launch / unfinished setup - show onboarding (after the run loop starts).
        DispatchQueue.main.async { [weak self] in self?.presentOnboardingIfNeeded() }
    }

    deinit {
        wakeTask?.cancel()
        pollTask?.cancel()
        DistributedNotificationCenter.default().removeObserver(self)
    }

    /// Background state polling. The native menu bar menu is not redrawn after it opens,
    /// and a window cannot be shown while the menu is tracking - so we keep health/the engine always
    /// fresh, so the menu is already correct when it opens and the window pops up as soon as
    /// a blocker appears (for example, the user took Globe in System Settings).
    private func startPolling() {
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self else { return }
                self.tick()
            }
        }
    }

    /// Light tick: only cheap checks (Globe via CFPreferences + Accessibility) and
    /// engine reconciliation. Layout list changes arrive via TIS notifications, not this timer.
    /// We do NOT show the onboarding window here - only the status in the menu; the window pops up only at launch.
    private func tick() {
        refreshGlobe()
        recomputeHealth()
        let run = EngineState.shouldRun(engineInputs)
        if run, !isRunning { startEngine() }
        else if !run, isRunning { stopEngine() }
        // the tap is dead for good (re-enable in the engine did not help) → recreate the engine.
        else if isRunning, engine?.health == .tapDisabled { startEngine() }
        syncCapsRemap()
    }

    /// After sleep/wake the event tap often dies - recreate the engine on wake.
    private func observeWake() {
        wakeTask = Task { @MainActor [weak self] in
            let center = NSWorkspace.shared.notificationCenter
            for await _ in center.notifications(named: NSWorkspace.didWakeNotification) {
                guard let self else { return }
                self.refreshIndicator()
                if self.isRunning { self.startEngine() }   // stop+recreate tap
            }
        }
    }

    @objc nonisolated private func enabledSourcesChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.refreshInputMenu()
            self?.reconcile()
        }
    }

    /// The optional gesture also needs the previous layout when there are three or more.
    private func syncSelectionObservation() {
        let observe = iconVisible || (config.correctWithDoubleShift && layouts.count > 2)
        guard observingSelection != observe else { return }
        observingSelection = observe
        let center = DistributedNotificationCenter.default()
        let name = InputSourceSwitcher.selectedSourceChanged
        if observingSelection {
            // AppKit suspends ordinary distributed notifications when Zwitch loses focus.
            center.addObserver(self, selector: #selector(inputSourceChanged(_:)), name: name,
                               object: nil, suspensionBehavior: .deliverImmediately)
        } else {
            center.removeObserver(self, name: name, object: nil)
        }
        refreshInputMenu()
        refreshIndicator()
    }

    @objc nonisolated private func inputSourceChanged(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in self?.refreshIndicator() }
    }

    private func refreshIndicator() {
        let next = observingSelection ? InputSourceSwitcher.currentLayoutIndicator() : nil
        if let old = currentInputSource?.id, old != next?.id, layouts.contains(old) {
            previousLayoutID = old
        }
        setIfChanged(\.currentInputSource, next)
    }

    private func refreshInputMenu() {
        setIfChanged(\.inputMenuSources, observingSelection ? InputSourceSwitcher.menuSources() : [])
    }

    func selectInputSource(_ id: String) {
        if !InputSourceSwitcher.selectMenuSource(id: id) {
            refreshInputMenu()
            NSSound.beep()
        }
        refreshIndicator()
    }

    /// List of all layouts enabled in the system - for Settings.
    func enabledSourceIDs() -> [String] { InputSourceSwitcher.enabledSelectableSourceIDs() }

    private func applyLayouts() {
        setIfChanged(\.layouts, enabledSourceIDs())   // all system-enabled layouts
        syncSelectionObservation()
    }

    private func correctLayout(at time: UInt64) {
        guard config.correctWithDoubleShift, isRunning, !isTesting, correctionTask == nil,
              !Permissions.isSecureInputActive,
              DispatchTime.now().uptimeNanoseconds &- time < 250_000_000,
              let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier,
              let pair = InputSourceSwitcher.correctionPair(previous: previousLayoutID) else { return }
        let pid = app.processIdentifier
        correctionTask = Task {
            defer { correctionTask = nil }
            guard let target = await correction.apply(pair: pair, pid: pid, bundleID: app.bundleIdentifier,
                                                      triggeredAt: time),
                  !Task.isCancelled, isRunning, config.correctWithDoubleShift,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  InputSourceSwitcher.currentSourceID() == pair.current, target != pair.current else { return }
            selectInputSource(target)
        }
    }

    func checkForUpdates() {
        // Keep the Dock icon in place while handing off to the next Sparkle session.
        let previousResult = updateResult
        updater.checkForUpdates()
        if updater.isShowingUI { previousResult?.window.close() }
    }

    var autoCheckUpdates: Bool {
        get { updater.automaticallyChecks }
        set {
            guard newValue != updater.automaticallyChecks else { return }
            objectWillChange.send()
            updater.automaticallyChecks = newValue
        }
    }

    /// @Published sends objectWillChange on EVERY assignment, even of the same value, and SwiftUI
    /// rebuilds MenuBarExtra → AppKit redraws the menu bar icon snapshots. From a tick every
    /// 3 s this cost ~0.8% CPU at idle (measured 2026-12-13). So fields that
    /// are updated by polling are assigned only on a real change.
    /// Safe for views that read permissions directly (hasAccessibility, actions): a change in
    /// Accessibility always changes health (.noAccessibility is the first priority in EngineState).
    private func setIfChanged<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppController, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }

    // MARK: - health (authoritative composition)

    /// Snapshot of inputs for the pure EngineState logic (tested in EngineStateTests).
    private var engineInputs: EngineInputs {
        EngineInputs(hasAccessibility: Permissions.hasAccessibility,
                     layoutCount: layouts.count,
                     triggerIsFn: triggerKind == .fn,
                     globeFree: globeFree,
                     userEnabled: userEnabled,
                     isRunning: isRunning,
                     tapDisabled: engine?.health == .tapDisabled,
                     secureInput: Permissions.isSecureInputActive)
    }

    func recomputeHealth() { setIfChanged(\.health, EngineState.health(engineInputs)) }

    func refreshGlobe() { setIfChanged(\.globeFree, globe.isGlobeFree()) }
    func refresh() { applyLayouts(); refreshGlobe(); recomputeHealth() }

    // MARK: - lifecycle

    func startEngine() {
        stopEngine()
        applyLayouts(); refreshGlobe()
        // Blockers (no permissions / <2 layouts / Fn while Globe is taken) - we do not start interception,
        // leaving native switching in place. The single source of truth is EngineState.
        guard !EngineState.isBlocked(engineInputs) else { recomputeHealth(); return }

        let switcher = InputSourceSwitcher()
        let controller = SwitchController(switcher: switcher) { [weak self] result in
            Task { @MainActor in
                self?.lastSwitch = "\(result.requested ?? "?") ok=\(result.ok)"
                self?.refreshIndicator()
            }
        }
        let engine = EventTapEngine(trigger: EventTapEngine.Trigger(triggerKind),
                                    suppress: .tap, delegate: controller)
        engine.onDoubleShift = { [weak self, weak engine] time in
            Task { @MainActor in
                guard let self, let engine, self.engine === engine else { return }
                self.correctLayout(at: time)
            }
        }
        engine.onHealthChange = { [weak self] _ in
            Task { @MainActor in self?.recomputeHealth() }
        }
        self.switchController = controller
        self.engine = engine
        do {
            try engine.start()
            isRunning = true
        } catch {
            NSLog("Zwitch[app] startEngine failed: \(error)")
            self.engine = nil; self.switchController = nil; isRunning = false
        }
        syncCapsRemap()
        recomputeHealth()
    }

    /// Reconciles the Caps Lock → F18 remap with the condition (trigger + engine + no Secure Input).
    /// A lag of up to 3 s at the start/end of Secure Input is acceptable.
    private func syncCapsRemap() {
        let want = CapsLockRemap.shouldBeActive(trigger: triggerKind, engineRunning: isRunning,
                                                secureInput: Permissions.isSecureInputActive)
        if want, !capsRemapActive {
            capsRemapActive = remapper.applyCapsLockRemap()
        } else if !want, capsRemapActive {
            remapper.removeCapsLockRemap()
            capsRemapActive = false
        }
    }

    func stopEngine() {
        correctionTask?.cancel()
        engine?.stop(); engine = nil; switchController = nil; isRunning = false
        // Unconditional: startEngine() begins with stopEngine(), so a remap left over
        // after a crash is removed at start - including when the engine is blocked.
        remapper.removeCapsLockRemap()
        capsRemapActive = false
        recomputeHealth()
    }

    func toggle() {
        userEnabled.toggle()
        if userEnabled { startEngine() } else { stopEngine() }
    }

    /// Bring interception in line with the state: stop it on a blocker, start it when the blocker clears.
    /// Called on layout list changes and when the menu or a settings window opens.
    func reconcile() {
        refresh()
        refreshIndicator()
        let run = EngineState.shouldRun(engineInputs)
        if run, !isRunning { startEngine() }       // started (permissions/Globe appeared, was not turned off)
        else if !run, isRunning { stopEngine() }   // stopped (blocker / turned off) - no conflict
    }

    // MARK: - settings

    var launchAtLoginEnabled: Bool {
        get { LaunchAtLogin.isEnabled }
        set {
            guard newValue != LaunchAtLogin.isEnabled else { return }
            if LaunchAtLogin.setEnabled(newValue) {
                config.launchAtLogin = newValue
            } else {
                objectWillChange.send()   // Read back the actual system state on failure.
            }
        }
    }

    /// The user dragged the icon out of the menu bar (⌘-drag): remember the hiding.
    /// Idempotent - a repeated call with an already hidden icon writes nothing.
    func hideIconByUser() {
        guard config.showMenuBarIcon else { return }
        config.showMenuBarIcon = false
    }

    // MARK: - permissions / Globe

    func requestAccessibility()   { Permissions.promptAccessibility() }

    func openPrivacyAccessibility()   { open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") }
    func openKeyboardSettings()       { open("x-apple.systempreferences:com.apple.preference.keyboard") }
    func openInputSources()           { open("x-apple.systempreferences:com.apple.Keyboard-Settings.extension?InputSources") }

    /// Open System Settings → Keyboard. Confirmed by tests: programmatically (CFPreferences,
    /// even + activateSettings -u) Globe is NOT freed live - the native one stays active,
    /// resulting in double switching. Only the GUI applies it live. All analogs behave the same.
    func freeGlobe() { openKeyboardSettings() }

    // MARK: - key tester

    func startKeyTest() {
        guard !isTesting else { return }
        let tester = KeyTester { [weak self] hit in
            Task { @MainActor in
                self?.lastTestedKey = "keyCode \(hit.keyCode)\(hit.isFlagsChanged ? " (модификатор)" : "")  fn=\(hit.fnFlag)  flags=0x\(String(hit.rawFlags, radix: 16))"
            }
        }
        if tester.start() { keyTester = tester; isTesting = true; lastTestedKey = "" }
    }

    /// Safe to call without an active test: we do not touch @Published if nothing changed.
    func stopKeyTest() {
        keyTester?.stop(); keyTester = nil
        setIfChanged(\.isTesting, false)
        setIfChanged(\.lastTestedKey, "")
    }

    private func open(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }

    // MARK: - onboarding window

    /// Show the setup window if there is a blocker (no permissions / <2 layouts / Fn while Globe is taken).
    /// If everything is fine - we do not bother the user.
    func presentOnboardingIfNeeded() {
        refresh()
        guard onboardingWindow == nil, EngineState.isBlocked(engineInputs) else { return }

        let host = NSHostingController(rootView:
            OnboardingView(controller: self, onClose: { [weak self] in self?.closeOnboarding() }))
        let win = NSWindow(contentViewController: host)
        win.title = "Zwitch"
        win.styleMask = [.titled, .closable]
        win.isReleasedWhenClosed = false
        win.center()
        // Closing with the red button does not call our onClose - the delegate clears the reference and returns
        // the activation policy to .accessory if no other window is open (otherwise a Dock icon would remain).
        let delegate = WindowCloseDelegate { [weak self] in
            self?.onboardingWindow = nil
            self?.onboardingWindowDelegate = nil
            self?.restoreAccessoryPolicyIfNoWindows()
        }
        win.delegate = delegate
        onboardingWindowDelegate = delegate
        onboardingWindow = win
        // An LSUIElement app without a Dock icon does not reliably bring a window to the front with just
        // makeKeyAndOrderFront - temporarily switch to .regular (as for Settings).
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
    }

    func closeOnboarding() {
        onboardingWindow?.close()   // triggers windowWillClose → the delegate clears the references
    }

    // MARK: - settings window

    /// Show settings. If the window already exists - bring it to the front, do not create a second one
    /// (a repeated app launch works the same way).
    func showSettings() {
        if let win = settingsWindow {
            bringToFront(win)
            return
        }
        let host = NSHostingController(rootView:
            SettingsView(controller: self, onClose: { [weak self] in self?.closeSettings() }))
        let win = SettingsWindow(contentViewController: host)
        win.title = strings.settingsTitle
        win.styleMask = [.titled, .closable]
        win.isReleasedWhenClosed = false
        win.center()
        let delegate = WindowCloseDelegate { [weak self] in
            // The key test must not outlive the window: onDisappear of NSHostingController is unreliable on close.
            self?.stopKeyTest()
            self?.settingsWindow = nil
            self?.settingsWindowDelegate = nil
            self?.restoreAccessoryPolicyIfNoWindows()
        }
        win.delegate = delegate
        settingsWindowDelegate = delegate
        settingsWindow = win
        bringToFront(win)
    }

    func closeSettings() {
        settingsWindow?.close()   // windowWillClose → the delegate clears the references and policy
    }

    // MARK: - update result

    /// Show Sparkle's localized message as a standalone window so the menu stays usable.
    private func showUpdateResult(_ error: NSError, style: NSAlert.Style) {
        let alert = NSAlert()
        alert.alertStyle = style
        alert.messageText = error.localizedDescription
        alert.informativeText = error.localizedRecoverySuggestion ?? ""
        let ok = alert.addButton(withTitle: "OK")
        alert.layout()
        let window = alert.window
        ok.target = window
        ok.action = #selector(NSWindow.close)
        window.isReleasedWhenClosed = false
        window.center()
        let delegate = WindowCloseDelegate { [weak self] in
            self?.updateResult = nil
            self?.updateResultDelegate = nil
            self?.restoreAccessoryPolicyIfNoWindows()
        }
        window.delegate = delegate
        updateResultDelegate = delegate
        updateResult = alert
        bringToFront(window)
    }

    /// Keep Zwitch in the Dock and Cmd+Tab until the last app or Sparkle window closes.
    func restoreAccessoryPolicyIfNoWindows() {
        guard settingsWindow == nil, onboardingWindow == nil, updateResult == nil,
              updater?.isShowingUI != true else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    /// An LSUIElement app does not bring a window to the front with just makeKeyAndOrderFront -
    /// switch to .regular for the duration of the display.
    private func bringToFront(_ win: NSWindow) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
    }
}

/// Clears the window reference on ANY close (including the red button), otherwise a repeated
/// window show would be blocked by a dangling reference.
@MainActor
final class WindowCloseDelegate: NSObject, NSWindowDelegate {
    private let onClose: () -> Void
    init(onClose: @escaping () -> Void) { self.onClose = onClose }
    nonisolated func windowWillClose(_ notification: Notification) {
        MainActor.assumeIsolated { onClose() }
    }
}

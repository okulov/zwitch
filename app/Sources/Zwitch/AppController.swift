import Foundation
import AppKit
import SwiftUI
import ZwitchCore
import ZwitchKit

/// Главный координатор. @MainActor — всё UI-состояние меняется только здесь.
/// Движок и SwitchController живут вне main; их колбэки делают hop на main.
@MainActor
final class AppController: ObservableObject {
    /// Единственный экземпляр — нужен и SwiftUI-сценам, и для показа онбординг-окна из кода.
    static let shared = AppController()

    @Published var health: EngineHealth = .disabled
    @Published var isRunning = false
    @Published var globeFree = true
    /// НЕ @Published: ни одна вьюха его не читает, а publish на каждом свитче перерисовывал иконку меню-бара.
    var lastSwitch = "—"
    @Published var layouts: [String] = []      // системные включённые раскладки
    @Published var config: ZwitchConfig
    /// Версия новой сборки, о которой сообщил апдейтер (nil — обновления нет). Значение ставит UpdaterService.
    @Published private(set) var updatePending: String?
    @Published var isTesting = false
    @Published var lastTestedKey = ""
    private var userEnabled = true        // пользователь не выключал вручную

    private var engine: EventTapEngine?
    private var switchController: SwitchController?
    private var keyTester: KeyTester?
    private let globe = GlobeKeyManager()
    private let store = ConfigStore()
    private var capsRemapActive = false
    private let remapper = KeyRemapper()   // Caps Lock → F18, живёт только пока движок запущен с триггером Caps Lock

    var triggerKind: TriggerKind { config.trigger }
    var strings: Strings { Strings(config.language) }
    /// Единый источник правды «что показывать» (тестируется в PresentationTests).
    var actions: UIActions {
        Presentation.actions(health: health,
                             hasInputMonitoring: Permissions.hasInputMonitoring,
                             hasAccessibility: Permissions.hasAccessibility)
    }
    var isProblem: Bool { Presentation.isProblem(health) }
    var hasAccessibility: Bool { Permissions.hasAccessibility }
    var launchAtLoginEnabled: Bool { LaunchAtLogin.isEnabled }
    /// Иконка в меню-баре: настройка пользователя, но проблема движка или ожидающее обновление её возвращают.
    var iconVisible: Bool {
        Presentation.isMenuBarIconVisible(showIcon: config.showMenuBarIcon, health: health,
                                          updatePending: updatePending != nil)
    }

    /// Человекочитаемое имя раскладки (без кода) — для меню/статуса.
    func displayName(_ id: String) -> String { InputSourceSwitcher.displayName(for: id) }

    private var wakeTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?
    private var onboardingWindow: NSWindow?
    private var onboardingWindowDelegate: WindowCloseDelegate?
    private var settingsWindow: NSWindow?
    private var settingsWindowDelegate: WindowCloseDelegate?
    /// Sparkle живёт весь процесс (плановые проверки раз в сутки).
    private var updater: UpdaterService!

    init() {
        self.config = store.load()
        updater = UpdaterService { [weak self] version in
            guard let self else { return }
            self.setIfChanged(\.updatePending, version)
            if version == nil { self.restoreAccessoryPolicyIfNoWindows() }
        }
        applyLayouts()
        refreshGlobe()
        startEngine()
        observeWake()
        startPolling()
        // Первый запуск / незавершённая настройка — показать онбординг (после старта рунлупа).
        DispatchQueue.main.async { [weak self] in self?.presentOnboardingIfNeeded() }
    }

    deinit { wakeTask?.cancel(); pollTask?.cancel() }

    /// Фоновый опрос состояния. Нативное меню-бар меню не перерисовывается после открытия,
    /// а окно нельзя показать во время трекинга меню — поэтому держим health/движок всегда
    /// свежими, чтобы меню при открытии уже было правильным, а окно всплывало по факту
    /// появления блокера (например, пользователь занял Globe в System Settings).
    private func startPolling() {
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                guard let self else { return }
                self.tick()
            }
        }
    }

    /// Лёгкий тик: только дешёвые проверки (Globe через CFPreferences + Accessibility) и
    /// согласование движка. НЕ дёргаем TIS (applyLayouts) на каждом тике — список раскладок
    /// меняется редко и освежается при открытии меню/настроек, на старте движка и в окне онбординга.
    /// Окно онбординга тут НЕ показываем — только статус в меню; окно всплывает лишь на запуске.
    private func tick() {
        refreshGlobe()
        recomputeHealth()
        let run = EngineState.shouldRun(engineInputs)
        if run, !isRunning { startEngine() }
        else if !run, isRunning { stopEngine() }
        // tap вырублен насовсем (re-enable в движке не помог) → пересоздаём движок.
        else if isRunning, engine?.health == .tapDisabled { startEngine() }
        syncCapsRemap()
    }

    /// После сна/пробуждения event tap часто умирает — пересоздаём движок на wake.
    private func observeWake() {
        wakeTask = Task { @MainActor [weak self] in
            let center = NSWorkspace.shared.notificationCenter
            for await _ in center.notifications(named: NSWorkspace.didWakeNotification) {
                guard let self, self.isRunning else { continue }
                self.startEngine()   // stop+recreate tap
            }
        }
    }

    /// Список всех включённых в системе раскладок — для Settings.
    func enabledSourceIDs() -> [String] { InputSourceSwitcher.enabledSelectableSourceIDs() }

    private func applyLayouts() {
        setIfChanged(\.layouts, enabledSourceIDs())   // все системные включённые раскладки
    }

    func checkForUpdates() { updater.checkForUpdates() }
    var autoCheckUpdates: Bool {
        get { updater.automaticallyChecks }
        set { updater.automaticallyChecks = newValue }
    }

    /// @Published шлёт objectWillChange на КАЖДОЕ присвоение, даже того же значения, и SwiftUI
    /// пересобирает MenuBarExtra → AppKit перерисовывает снимки иконки меню-бара. Из тика раз
    /// в 3 с это стоило ~0.8% CPU в простое (замер 2026-12-13). Поэтому поля, которые
    /// обновляются по опросу, присваиваем только при реальном изменении.
    /// Безопасно для вьюх, читающих права напрямую (hasAccessibility, actions): смена
    /// Accessibility всегда меняет health (.noAccessibility — первый приоритет в EngineState).
    private func setIfChanged<T: Equatable>(_ keyPath: ReferenceWritableKeyPath<AppController, T>, _ value: T) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }

    // MARK: - health (авторитетная композиция)

    /// Снимок входов для чистой логики EngineState (тестируется в EngineStateTests).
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
        // Блокеры (нет прав / <2 раскладок / Fn при занятом Globe) — не запускаем перехват,
        // оставляем нативное переключение. Единый источник правды — EngineState.
        guard !EngineState.isBlocked(engineInputs) else { recomputeHealth(); return }

        let switcher = InputSourceSwitcher()
        let controller = SwitchController(switcher: switcher) { [weak self] result in
            Task { @MainActor in self?.lastSwitch = "\(result.requested ?? "?") ok=\(result.ok)" }
        }
        let engine = EventTapEngine(trigger: EventTapEngine.Trigger(triggerKind),
                                    suppress: .tap, delegate: controller)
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

    /// Согласует назначение Caps Lock → F18 с условием (триггер + движок + нет Secure Input).
    /// Лаг до 3 с при старте/конце Secure Input допустим.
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
        engine?.stop(); engine = nil; switchController = nil; isRunning = false
        // Безусловно: startEngine() начинается со stopEngine(), поэтому назначение, оставшееся
        // после краша, снимается при старте — в том числе когда движок заблокирован.
        remapper.removeCapsLockRemap()
        capsRemapActive = false
        recomputeHealth()
    }

    func toggle() {
        userEnabled.toggle()
        if userEnabled { startEngine() } else { stopEngine() }
    }

    /// Привести перехват в соответствие со состоянием: снять при блокере, поднять при снятии.
    /// Вызывается при открытии меню/настроек. Фикс конфликта, если блокер возник во время работы.
    func reconcile() {
        refresh()
        let run = EngineState.shouldRun(engineInputs)
        if run, !isRunning { startEngine() }       // подняли (права/Globe появились, не выключали)
        else if !run, isRunning { stopEngine() }   // сняли (блокер / выключено) — без конфликта
    }

    // MARK: - settings

    /// Применить новый конфиг: сохранить, пересчитать раскладки, перезапустить движок.
    /// Применить настройки из окна (staged): триггер, язык, автозапуск, автопроверка обновлений — одним «Готово».
    func apply(trigger: TriggerKind, language: AppLanguage, launchAtLogin: Bool, showMenuBarIcon: Bool,
               autoCheckUpdates: Bool) {
        config.trigger = trigger
        config.language = language
        config.showMenuBarIcon = showMenuBarIcon
        store.save(config)
        if launchAtLogin != LaunchAtLogin.isEnabled { setLaunchAtLogin(launchAtLogin) }
        if autoCheckUpdates != self.autoCheckUpdates { self.autoCheckUpdates = autoCheckUpdates }   // пишем только изменение
        applyLayouts()
        if userEnabled { startEngine() } else { stopEngine() }   // уважаем ручное выкл.
    }

    /// Пользователь вытащил иконку из меню-бара (⌘-перетаскивание): запоминаем скрытие.
    /// Идемпотентно — повторный вызов с уже скрытой иконкой ничего не пишет.
    func hideIconByUser() {
        guard config.showMenuBarIcon else { return }
        config.showMenuBarIcon = false
        store.save(config)
    }

    // MARK: - permissions / Globe

    func requestAccessibility()   { Permissions.promptAccessibility() }

    func openPrivacyAccessibility()   { open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") }
    func openKeyboardSettings()       { open("x-apple.systempreferences:com.apple.preference.keyboard") }

    /// Открыть System Settings → Keyboard. Подтверждено тестами: программно (CFPreferences,
    /// даже + activateSettings -u) Globe live НЕ освобождается — нативный остаётся активен,
    /// получается двойное переключение. Только GUI применяет это вживую. Все аналоги так же.
    func freeGlobe() { openKeyboardSettings() }

    // MARK: - язык / автозапуск / key-tester


    func setLaunchAtLogin(_ on: Bool) {
        if LaunchAtLogin.setEnabled(on) {           // конфиг сохраняем только если SMAppService отработал
            config.launchAtLogin = on; store.save(config)
        }
        objectWillChange.send()                     // UI читает фактический SMAppService.status
    }

    func startKeyTest() {
        guard !isTesting else { return }
        let tester = KeyTester { [weak self] hit in
            Task { @MainActor in
                self?.lastTestedKey = "keyCode \(hit.keyCode)\(hit.isFlagsChanged ? " (модификатор)" : "")  fn=\(hit.fnFlag)  flags=0x\(String(hit.rawFlags, radix: 16))"
            }
        }
        if tester.start() { keyTester = tester; isTesting = true; lastTestedKey = "" }
    }

    /// Безопасно звать без активного теста: @Published не трогаем, если ничего не менялось.
    func stopKeyTest() {
        keyTester?.stop(); keyTester = nil
        setIfChanged(\.isTesting, false)
        setIfChanged(\.lastTestedKey, "")
    }

    private func open(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }

    // MARK: - онбординг-окно

    /// Показать окно настройки, если есть блокер (нет прав / <2 раскладок / Fn при занятом Globe).
    /// Если всё ок — не дёргаем пользователя.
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
        // Закрытие крестиком не зовёт наш onClose — делегат сбрасывает ссылку и возвращает
        // activation policy в .accessory, если другое окно не открыто (иначе осталась бы иконка в Dock).
        let delegate = WindowCloseDelegate { [weak self] in
            self?.onboardingWindow = nil
            self?.onboardingWindowDelegate = nil
            self?.restoreAccessoryPolicyIfNoWindows()
        }
        win.delegate = delegate
        onboardingWindowDelegate = delegate
        onboardingWindow = win
        // LSUIElement-приложение без Dock-иконки не выводит окно на фронт надёжно одним
        // makeKeyAndOrderFront — временно переключаемся в .regular (как для Settings).
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
    }

    func closeOnboarding() {
        onboardingWindow?.close()   // дёрнет windowWillClose → делегат сбросит ссылки
    }

    // MARK: - окно настроек

    /// Показать настройки. Если окно уже есть — выводим его на фронт, второе не создаём
    /// (так же работает повторный запуск приложения).
    func showSettings() {
        if let win = settingsWindow {
            bringToFront(win)
            return
        }
        let host = NSHostingController(rootView:
            SettingsView(controller: self, onClose: { [weak self] in self?.closeSettings() }))
        let win = NSWindow(contentViewController: host)
        win.title = strings.settingsTitle
        win.styleMask = [.titled, .closable]
        win.isReleasedWhenClosed = false
        win.center()
        let delegate = WindowCloseDelegate { [weak self] in
            // Тест клавиш не должен пережить окно: onDisappear у NSHostingController при закрытии ненадёжен.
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
        settingsWindow?.close()   // windowWillClose → делегат сбросит ссылки и policy
    }

    /// .accessory (нет Dock-иконки) только когда закрыты ОБА окна и Sparkle не показывает своё:
    /// иначе закрытие одного спрятало бы Zwitch из Dock/Cmd+Tab при открытом другом.
    func restoreAccessoryPolicyIfNoWindows() {
        guard settingsWindow == nil, onboardingWindow == nil, updater?.isShowingUI != true else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    /// LSUIElement-приложение не выводит окно на фронт одним makeKeyAndOrderFront —
    /// на время показа переключаемся в .regular.
    private func bringToFront(_ win: NSWindow) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.orderFrontRegardless()
    }
}

/// Сбрасывает ссылку на окно при ЛЮБОМ закрытии (включая красную кнопку), иначе повторный
/// показ окна был бы заблокирован висящей ссылкой. Общий для онбординга и настроек.
@MainActor
final class WindowCloseDelegate: NSObject, NSWindowDelegate {
    private let onClose: () -> Void
    init(onClose: @escaping () -> Void) { self.onClose = onClose }
    nonisolated func windowWillClose(_ notification: Notification) {
        MainActor.assumeIsolated { onClose() }
    }
}

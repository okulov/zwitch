import Foundation
import AppKit
import SwiftUI
import LangSwitchCore
import LangSwitchKit

/// Главный координатор. @MainActor — всё UI-состояние меняется только здесь.
/// Движок и SwitchController живут вне main; их колбэки делают hop на main.
@MainActor
final class AppController: ObservableObject {
    @Published var health: EngineHealth = .disabled
    @Published var isRunning = false
    @Published var globeFree = true
    @Published var lastSwitch = "—"
    @Published var layouts: [String] = []      // системные включённые раскладки
    @Published var config: ZwitchConfig
    @Published var isTesting = false
    @Published var lastTestedKey = ""
    private var userEnabled = true        // пользователь не выключал вручную

    private var engine: EventTapEngine?
    private var switchController: SwitchController?
    private var keyTester: KeyTester?
    private let globe = GlobeKeyManager()
    private let store = ConfigStore()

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

    /// Человекочитаемое имя раскладки (без кода) — для меню/статуса.
    func displayName(_ id: String) -> String { InputSourceSwitcher.displayName(for: id) }

    private var wakeTask: Task<Void, Never>?

    init() {
        self.config = store.load()
        applyLayouts()
        refreshGlobe()
        startEngine()
        observeWake()
    }

    deinit { wakeTask?.cancel() }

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
        layouts = enabledSourceIDs()   // все системные включённые раскладки
    }

    // MARK: - health (авторитетная композиция)

    func recomputeHealth() {
        if !Permissions.hasAccessibility    { health = .noAccessibility; return }
        if layouts.count < 2                { health = .needsLayouts;    return }
        // Globe занят системой + Fn-триггер — блокер ВНЕ зависимости от isRunning:
        // мы намеренно не запускаем перехват, чтобы работал нативный Fn (база), пока не освободят.
        if triggerKind == .fn && !globeFree { health = .globeNotFree;    return }
        if !isRunning                       { health = .disabled;        return }
        if engine?.health == .tapDisabled   { health = .tapDisabled;     return }
        if Permissions.isSecureInputActive  { health = .secureInput;     return }
        health = .active
    }

    func refreshGlobe() { globeFree = globe.isGlobeFree() }
    func refresh() { applyLayouts(); refreshGlobe(); recomputeHealth() }

    /// Появился ли блокер, при котором Zwitch НЕ должен перехватывать.
    private var isBlocked: Bool {
        !Permissions.hasAccessibility
        || layouts.count < 2
        || (triggerKind == .fn && !globeFree)
    }

    // MARK: - lifecycle

    func startEngine() {
        stopEngine()
        refreshGlobe()
        guard layouts.count >= 2 else { recomputeHealth(); return }
        // Если Globe занят системой при Fn-триггере — НЕ перехватываем: оставляем нативное
        // переключение (база), пока юзер не освободит Globe (вручную или кнопкой). Иначе конфликт.
        if triggerKind == .fn && !globeFree { recomputeHealth(); return }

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
        recomputeHealth()
    }

    func stopEngine() {
        engine?.stop(); engine = nil; switchController = nil; isRunning = false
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
        if isBlocked {
            if isRunning { stopEngine() }      // не конфликтуем с нативным переключением
        } else if userEnabled && !isRunning {
            startEngine()
        }
    }

    // MARK: - settings

    /// Применить новый конфиг: сохранить, пересчитать раскладки, перезапустить движок.
    func reconfigure(trigger: TriggerKind) {
        config.trigger = trigger   // язык/launchAtLogin сохраняем
        store.save(config)
        applyLayouts()
        if userEnabled { startEngine() } else { stopEngine() }   // уважаем ручное выкл.
    }

    // MARK: - permissions / Globe

    func requestAccessibility()   { Permissions.promptAccessibility() }

    func openPrivacyAccessibility()   { open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") }
    func openKeyboardSettings()       { open("x-apple.systempreferences:com.apple.preference.keyboard") }

    /// Освобождение Globe — через System Settings (там значение применяется ВЖИВУЮ).
    /// Программную запись НЕ делаем: её isGlobeFree() читал бы обратно как «свободно»,
    /// хотя система не подхватила live → Zwitch стартовал бы и конфликтовал с нативным Globe.
    func freeGlobe() { openKeyboardSettings() }

    // MARK: - язык / автозапуск / key-tester

    func setLanguage(_ l: AppLanguage) { config.language = l; store.save(config) }

    func setLaunchAtLogin(_ on: Bool) {
        config.launchAtLogin = on; store.save(config)
        LaunchAtLogin.setEnabled(on)
        objectWillChange.send()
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

    func stopKeyTest() {
        keyTester?.stop(); keyTester = nil; isTesting = false; lastTestedKey = ""
    }

    private func open(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }
}

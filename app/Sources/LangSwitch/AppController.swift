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
    @Published var layouts: [String] = []      // эффективные (configured ∩ enabled)
    @Published var missingLayouts: [String] = []
    @Published var config: ZwitchConfig
    @Published var isTesting = false
    @Published var lastTestedKey = ""
    @Published var globeApplied = false   // freeGlobe записан, но live-подхват требует перезахода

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
    var hasInputMonitoring: Bool { Permissions.hasInputMonitoring }
    var hasAccessibility: Bool { Permissions.hasAccessibility }
    var launchAtLoginEnabled: Bool { LaunchAtLogin.isEnabled }

    /// Человекочитаемое имя раскладки (без кода) — для меню/статуса.
    func displayName(_ id: String) -> String { InputSourceSwitcher.displayName(for: id) }
    /// (id, имя) для настроек.
    func enabledSourcesWithNames() -> [(id: String, name: String)] {
        InputSourceSwitcher.enabledSelectableSources()
    }

    init() {
        var cfg = store.load()
        // первый запуск: раскладок не выбрано → берём первые 2 включённые
        if cfg.layoutIDs.isEmpty {
            cfg.layoutIDs = Array(InputSourceSwitcher.enabledSelectableSourceIDs().prefix(2))
            store.save(cfg)
        }
        self.config = cfg
        applyLayouts()
        refreshGlobe()
        startEngine()
    }

    /// Список всех включённых в системе раскладок — для Settings.
    func enabledSourceIDs() -> [String] { InputSourceSwitcher.enabledSelectableSourceIDs() }

    private func applyLayouts() {
        let r = LayoutSelection.effective(configured: config.layoutIDs,
                                          enabled: enabledSourceIDs())
        layouts = r.layouts
        missingLayouts = r.missing
    }

    // MARK: - health (авторитетная композиция)

    func recomputeHealth() {
        if !Permissions.hasAccessibility   { health = .noAccessibility;   return }
        if !Permissions.hasInputMonitoring { health = .noInputMonitoring; return }
        if layouts.count < 2               { health = .needsLayouts;      return }
        if !isRunning                      { health = .disabled;          return }
        if engine?.health == .tapDisabled  { health = .tapDisabled;       return }
        if triggerKind == .fn && !globeFree { health = .globeNotFree;     return }
        health = .active
    }

    func refreshGlobe() {
        globeFree = globe.isGlobeFree()
        if globeFree { globeApplied = false }   // реально свободен — сбрасываем «применено»
    }
    func refresh() { applyLayouts(); refreshGlobe(); recomputeHealth() }

    // MARK: - lifecycle

    func startEngine() {
        stopEngine()
        guard layouts.count >= 2 else { recomputeHealth(); return }
        // НЕ гейтим по правам заранее: попытка engine.start() дойдёт до tapCreate,
        // что регистрирует приложение в списке Input Monitoring. Ошибку поймаем ниже.

        let switcher = InputSourceSwitcher(sourceIDs: layouts)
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

    func toggle() { isRunning ? stopEngine() : startEngine() }

    // MARK: - settings

    /// Применить новый конфиг: сохранить, пересчитать раскладки, перезапустить движок.
    func reconfigure(trigger: TriggerKind, layoutIDs: [String]) {
        // меняем ТОЛЬКО триггер и раскладки — язык/launchAtLogin сохраняем
        config.trigger = trigger
        config.layoutIDs = layoutIDs
        store.save(config)
        applyLayouts()
        startEngine()   // stop+start с новым конфигом
    }

    // MARK: - permissions / Globe

    func requestInputMonitoring() { _ = Permissions.requestInputMonitoring(); recomputeHealth() }
    func requestAccessibility()   { Permissions.promptAccessibility() }
    func checkAndEnable()         { refresh(); startEngine() }

    func openPrivacyInputMonitoring() { open("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") }
    func openPrivacyAccessibility()   { open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") }
    func openKeyboardSettings()       { open("x-apple.systempreferences:com.apple.preference.keyboard") }

    func freeGlobe() {
        if globe.freeGlobe() { globeApplied = true }   // записано; live-эффект — после перезахода
        refresh()
    }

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

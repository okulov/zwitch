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
    @Published var layouts: [String] = []

    let trigger: EventTapEngine.Trigger
    private var engine: EventTapEngine?
    private var switchController: SwitchController?
    private let globe = GlobeKeyManager()

    var hasInputMonitoring: Bool { Permissions.hasInputMonitoring }
    var hasAccessibility: Bool { Permissions.hasAccessibility }

    init(trigger: EventTapEngine.Trigger = .fn) {
        self.trigger = trigger
        self.layouts = Array(InputSourceSwitcher.enabledSelectableSourceIDs().prefix(2))
        refreshGlobe()
        startEngine()   // если прав нет — стартует guard, engine не «залипает»
    }

    // MARK: - health (авторитетная композиция, а не разрозненные присваивания)

    func recomputeHealth() {
        if !Permissions.hasInputMonitoring { health = .noInputMonitoring; return }
        if !Permissions.hasAccessibility   { health = .noAccessibility;   return }
        if layouts.count < 2                { health = .needsLayouts;      return }
        if !isRunning                       { health = .disabled;          return }
        if engine?.health == .tapDisabled   { health = .tapDisabled;       return }
        if trigger == .fn && !globeFree     { health = .globeNotFree;      return }
        health = .active
    }

    func refreshGlobe() { globeFree = globe.isGlobeFree() }

    func refresh() { refreshGlobe(); recomputeHealth() }

    // MARK: - lifecycle

    func startEngine() {
        stopEngine()   // снести прежний (в т.ч. после failed start) — фикс бага ретрая
        guard Permissions.hasInputMonitoring, Permissions.hasAccessibility else { recomputeHealth(); return }
        guard layouts.count >= 2 else { recomputeHealth(); return }

        let switcher = InputSourceSwitcher(sourceIDs: layouts)
        let controller = SwitchController(switcher: switcher) { [weak self] result in
            Task { @MainActor in self?.lastSwitch = "\(result.requested ?? "?") ok=\(result.ok)" }
        }
        let engine = EventTapEngine(trigger: trigger, suppress: .tap, delegate: controller)
        engine.onHealthChange = { [weak self] _ in
            Task { @MainActor in self?.recomputeHealth() }   // авторитетно пересчитываем
        }
        self.switchController = controller
        self.engine = engine
        do {
            try engine.start()
            isRunning = true
        } catch {
            self.engine = nil               // не оставляем «залипший» движок
            self.switchController = nil
            isRunning = false
        }
        recomputeHealth()
    }

    func stopEngine() {
        engine?.stop()
        engine = nil
        switchController = nil
        isRunning = false
        recomputeHealth()
    }

    func toggle() { isRunning ? stopEngine() : startEngine() }

    // MARK: - permissions / Globe (по явному клику)

    func requestInputMonitoring() { _ = Permissions.requestInputMonitoring(); recomputeHealth() }
    func requestAccessibility()   { Permissions.promptAccessibility() }   // async-диалог
    func checkAndEnable()         { refreshGlobe(); startEngine() }

    func openPrivacyInputMonitoring() { open("x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") }
    func openPrivacyAccessibility()   { open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") }
    func openKeyboardSettings()       { open("x-apple.systempreferences:com.apple.preference.keyboard") }

    /// Освободить Globe по явному действию (live-verify — следующий инкремент).
    func freeGlobe() { _ = globe.freeGlobe(); refresh() }

    private func open(_ urlString: String) {
        if let url = URL(string: urlString) { NSWorkspace.shared.open(url) }
    }
}

import Foundation
import SwiftUI
import LangSwitchCore
import LangSwitchKit

/// Главный координатор. @MainActor — всё UI-состояние меняется только здесь.
/// Движок и SwitchController живут вне main; их колбэки делают hop на main.
@MainActor
final class AppController: ObservableObject {
    @Published var health: EngineHealth = .noInputMonitoring
    @Published var isRunning = false
    @Published var globeFree = true
    @Published var lastSwitch = "—"
    @Published var layouts: [String] = []

    let trigger: EventTapEngine.Trigger
    private var engine: EventTapEngine?
    private var switchController: SwitchController?
    private let globe = GlobeKeyManager()

    init(trigger: EventTapEngine.Trigger = .fn) {
        self.trigger = trigger
        self.layouts = Array(InputSourceSwitcher.enabledSelectableSourceIDs().prefix(2))
        refreshGlobe()
        startEngine()
    }

    func refreshGlobe() { globeFree = globe.isGlobeFree() }

    /// Пересобрать наблюдаемое состояние (Globe + health движка).
    func refresh() {
        refreshGlobe()
        if let engine { health = engine.health }
    }

    /// Эффективное состояние для UI: композиция health движка + свободы Globe (Codex).
    var effectiveHealth: EngineHealth {
        if trigger == .fn && !globeFree && health == .active { return .globeNotFree }
        return health
    }

    func startEngine() {
        guard engine == nil, layouts.count >= 2 else { return }
        let switcher = InputSourceSwitcher(sourceIDs: layouts)
        let controller = SwitchController(switcher: switcher) { [weak self] result in
            Task { @MainActor in
                self?.lastSwitch = "\(result.requested ?? "?") ok=\(result.ok)"
            }
        }
        let engine = EventTapEngine(trigger: trigger, suppress: .tap, delegate: controller)
        engine.onHealthChange = { [weak self] h in
            Task { @MainActor in self?.health = h }
        }
        self.switchController = controller
        self.engine = engine
        do {
            try engine.start()
            isRunning = true
            health = engine.health
        } catch {
            isRunning = false
            health = engine.health   // отражает причину (no Input Monitoring / Accessibility)
        }
    }

    func stopEngine() {
        engine?.stop()
        engine = nil
        switchController = nil
        isRunning = false
    }

    func toggle() { isRunning ? stopEngine() : startEngine() }

    /// Освободить Globe по явному действию пользователя (+ напомнить про verify).
    func freeGlobe() {
        _ = globe.freeGlobe()
        refreshGlobe()
    }
}

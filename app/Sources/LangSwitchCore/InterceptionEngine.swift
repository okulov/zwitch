/// Сменный движок перехвата. v1 — EventTapEngine (CGEventTap, в таргете приложения).
/// v2 (если спайк по Fn провалится) — DriverEngine (DriverKit), без переписывания остального.
///
/// Движок лишь поставляет дискретные TriggerEvent и принимает решение fire наружу;
/// вся логика tap-vs-hold живёт в TriggerStateMachine, переключение — в делегате.

public protocol InterceptionEngineDelegate: AnyObject, Sendable {
    /// Распознан чистый tap триггера — пора переключить раскладку.
    func engineDidFire()
}

public enum EngineHealth: Equatable, Sendable, CaseIterable {
    case active
    case disabled           // перехват выключен пользователем (не ошибка)
    case needsLayouts       // включено < 2 раскладок
    case noInputMonitoring
    case noAccessibility
    case tapDisabled
    case globeNotFree       // AppleFnUsageType != 0 при Fn-триггере
    case secureInput
}

public protocol InterceptionEngine: AnyObject {
    var health: EngineHealth { get }
    func start() throws
    func stop()
}

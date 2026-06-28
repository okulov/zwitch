/// Единый источник правды: какие действия/блоки показывать для данного состояния.
/// И меню, и Settings рендерят ИЗ этой чистой структуры — отсюда консистентность.
/// Покрыто тестами, чтобы состояния не рассинхронились.

public struct UIActions: Equatable, Sendable {
    public var requestAccessibility = false
    public var needsLayoutsHint = false
    public var freeGlobe = false
    public var checkAndEnable = false
}

public enum Presentation {
    /// Проблемные состояния, требующие действий онбординга.
    /// .active и .disabled — НЕ проблемы (выключено пользователем — норма).
    public static func isProblem(_ health: EngineHealth) -> Bool {
        switch health {
        case .active, .disabled, .secureInput: return false   // secureInput транзиентно, не чинится действием
        default: return true
        }
    }

    public static func actions(health: EngineHealth,
                               hasInputMonitoring: Bool,
                               hasAccessibility: Bool) -> UIActions {
        var a = UIActions()
        guard isProblem(health) else { return a }   // .active / .disabled → ничего
        // Input Monitoring пользователю не показываем: для session-tap достаточно Accessibility
        // (после его выдачи ListenEvent-доступ удовлетворяется сам). hasInputMonitoring не учитываем.
        a.requestAccessibility = !hasAccessibility
        a.needsLayoutsHint = (health == .needsLayouts)
        a.freeGlobe = (health == .globeNotFree)
        // globeNotFree = уже работает, переподключать не надо; остальным проблемам — check
        a.checkAndEnable = (health != .globeNotFree)
        return a
    }
}

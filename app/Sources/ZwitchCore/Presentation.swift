/// Единый источник правды: какие действия/блоки показывать для данного состояния.
/// И меню, и Settings рендерят ИЗ этой чистой структуры — отсюда консистентность.
/// Покрыто тестами, чтобы состояния не рассинхронились.

public struct UIActions: Equatable, Sendable {
    public var requestAccessibility = false
    public var needsLayoutsHint = false
    public var freeGlobe = false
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

    /// Видна ли иконка меню-бара. Скрытая иконка всё равно появляется при проблеме
    /// (чтобы пользователь увидел, что движок сломан) и при найденном обновлении.
    /// Secure Input — не проблема (транзиентно), иконку не показывает.
    public static func isMenuBarIconVisible(showIcon: Bool,
                                            health: EngineHealth,
                                            updatePending: Bool) -> Bool {
        showIcon || isProblem(health) || updatePending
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
        return a
    }
}

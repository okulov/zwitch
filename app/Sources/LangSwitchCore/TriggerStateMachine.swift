/// Чистая логика tap-vs-hold для клавиши-триггера (Fn / Caps / Right Cmd).
/// Перенесено из spike/TriggerCore без изменений — покрыто тестами.

public enum TriggerEvent: Equatable, Sendable {
    case triggerDown
    case triggerUp
    case otherKey
    case timeout
}

public enum TriggerAction: Equatable, Sendable {
    case none
    case fire
}

public struct TriggerStateMachine: Sendable {
    private enum State {
        case idle
        case pending
        case disqualified
    }

    private var state: State = .idle

    public init() {}

    /// Сброс на границе жизненного цикла (recreate tap, потеря triggerHeld и т.п.),
    /// чтобы спурьезный triggerUp после восстановления не дал ложный fire.
    public mutating func reset() { state = .idle }

    public mutating func handle(_ event: TriggerEvent) -> TriggerAction {
        switch (state, event) {
        case (.idle, .triggerDown):
            state = .pending

        case (.pending, .triggerUp):
            state = .idle
            return .fire

        case (.pending, .otherKey),
             (.pending, .timeout):
            state = .disqualified

        case (.disqualified, .triggerUp):
            state = .idle

        case (.pending, .triggerDown):
            state = .pending          // autorepeat в pending — остаёмся кандидатом

        case (.disqualified, .triggerDown):
            break                     // ужесточение: остаёмся disqualified до triggerUp

        default:
            break
        }
        return .none
    }
}

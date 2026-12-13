/// Pure tap-vs-hold logic for the trigger key (Fn / Caps / Right Cmd).
/// Originally prototyped in a spike harness, unchanged since - covered by tests.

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

    /// Reset at a lifecycle boundary (tap recreate, lost triggerHeld, etc.),
    /// so a spurious triggerUp after recovery does not cause a false fire.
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
            state = .pending          // autorepeat while pending - stay a candidate

        case (.disqualified, .triggerDown):
            break                     // tightening: stay disqualified until triggerUp

        default:
            break
        }
        return .none
    }
}

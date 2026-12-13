/// Classification of events from the remapped Caps Lock (arrives as F18 keyDown/keyUp).

public enum KeyEventKind: Sendable {
    case keyDown, keyUp, flagsChanged, other
}

/// Decision for an event: fire a switch and/or suppress the event.
public struct TriggerDecision: Equatable, Sendable {
    public let fire: Bool
    public let suppress: Bool

    public init(fire: Bool, suppress: Bool) {
        self.fire = fire
        self.suppress = suppress
    }

    /// Do not fire, do not suppress.
    public static let pass = TriggerDecision(fire: false, suppress: false)
}

public enum CapsTrigger {
    /// Virtual keyCode of F18.
    public static let remappedKeyCode: Int64 = 79

    /// Only an F18 keyDown without autorepeat fires; F18 keyDown/keyUp are always suppressed.
    /// The flagsChanged of a real Caps Lock passes through: if the remap did not take effect, we do not interfere with the system.
    public static func decide(kind: KeyEventKind, keyCode: Int64, isAutorepeat: Bool) -> TriggerDecision {
        guard keyCode == remappedKeyCode else { return .pass }
        switch kind {
        case .keyDown: return TriggerDecision(fire: !isAutorepeat, suppress: true)
        case .keyUp:   return TriggerDecision(fire: false, suppress: true)
        case .flagsChanged, .other: return .pass
        }
    }
}

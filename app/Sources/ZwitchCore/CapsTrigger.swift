/// Классификация событий переназначенного Caps Lock (приходит как F18 keyDown/keyUp).

public enum KeyEventKind: Sendable {
    case keyDown, keyUp, flagsChanged, other
}

/// Решение для события: стрелять переключением и/или подавлять событие.
public struct TriggerDecision: Equatable, Sendable {
    public let fire: Bool
    public let suppress: Bool

    public init(fire: Bool, suppress: Bool) {
        self.fire = fire
        self.suppress = suppress
    }

    /// Не стрелять, не подавлять.
    public static let pass = TriggerDecision(fire: false, suppress: false)
}

public enum CapsTrigger {
    /// Виртуальный keyCode F18.
    public static let remappedKeyCode: Int64 = 79

    /// Стреляет только keyDown F18 без автоповтора; keyDown/keyUp F18 всегда подавляются.
    /// flagsChanged настоящего Caps Lock проходит: если назначение не встало, не мешаем системе.
    public static func decide(kind: KeyEventKind, keyCode: Int64, isAutorepeat: Bool) -> TriggerDecision {
        guard keyCode == remappedKeyCode else { return .pass }
        switch kind {
        case .keyDown: return TriggerDecision(fire: !isAutorepeat, suppress: true)
        case .keyUp:   return TriggerDecision(fire: false, suppress: true)
        case .flagsChanged, .other: return .pass
        }
    }
}

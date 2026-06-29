/// Интерпретация системного ключа `com.apple.HIToolbox` → `AppleFnUsageType`.
/// Подтверждено эмпирически: `0` = Do Nothing (Globe свободен для нашего триггера).
/// Остальные значения трактуем как «занят» БЕЗ догадок о конкретном поведении
/// (точный маппинг 1/2/3 не подтверждён — не выдумываем).

public enum GlobeFnUsage: Equatable, Sendable {
    case doNothing
    case occupied(Int)

    public init(rawValue: Int) {
        self = rawValue == 0 ? .doNothing : .occupied(rawValue)
    }

    /// Свободен ли Globe/Fn для использования как наш триггер.
    public var isFreeForTrigger: Bool {
        if case .doNothing = self { return true }
        return false
    }
}

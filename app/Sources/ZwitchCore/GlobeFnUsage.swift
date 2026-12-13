/// Interpretation of the system key `com.apple.HIToolbox` → `AppleFnUsageType`.
/// Confirmed empirically: `0` = Do Nothing (Globe is free for our trigger).
/// Other values are treated as "taken" WITHOUT guessing the specific behavior
/// (the exact mapping of 1/2/3 is not confirmed - we do not make it up).

public enum GlobeFnUsage: Equatable, Sendable {
    case doNothing
    case occupied(Int)

    public init(rawValue: Int) {
        self = rawValue == 0 ? .doNothing : .occupied(rawValue)
    }

    /// Whether Globe/Fn is free to use as our trigger.
    public var isFreeForTrigger: Bool {
        if case .doNothing = self { return true }
        return false
    }
}

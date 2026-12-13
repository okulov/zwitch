/// Pure interception state logic - the single source of truth for:
///  - which EngineHealth to show,
///  - whether the engine should be running (reconcile).
/// Extracted from AppController and COVERED by tests: this is exactly the logic we broke many times.

public struct EngineInputs: Equatable, Sendable {
    public var hasAccessibility: Bool
    public var layoutCount: Int
    public var triggerIsFn: Bool
    public var globeFree: Bool
    public var userEnabled: Bool      // the user did not turn it off manually
    public var isRunning: Bool        // the engine is actually running
    public var tapDisabled: Bool      // the system disabled the tap
    public var secureInput: Bool      // Secure Input is active

    public init(hasAccessibility: Bool, layoutCount: Int, triggerIsFn: Bool,
                globeFree: Bool, userEnabled: Bool, isRunning: Bool,
                tapDisabled: Bool, secureInput: Bool) {
        self.hasAccessibility = hasAccessibility
        self.layoutCount = layoutCount
        self.triggerIsFn = triggerIsFn
        self.globeFree = globeFree
        self.userEnabled = userEnabled
        self.isRunning = isRunning
        self.tapDisabled = tapDisabled
        self.secureInput = secureInput
    }
}

public enum EngineState {
    /// Blocker: interception must NOT run (no permissions / <2 layouts / Fn while Globe is taken).
    public static func isBlocked(_ i: EngineInputs) -> Bool {
        !i.hasAccessibility || i.layoutCount < 2 || (i.triggerIsFn && !i.globeFree)
    }

    /// Whether the engine should be running (for reconcile): the user wants it and there is no blocker.
    public static func shouldRun(_ i: EngineInputs) -> Bool {
        i.userEnabled && !isBlocked(i)
    }

    /// Resulting status for the UI.
    public static func health(_ i: EngineInputs) -> EngineHealth {
        if !i.hasAccessibility            { return .noAccessibility }
        if i.layoutCount < 2              { return .needsLayouts }
        if i.triggerIsFn && !i.globeFree  { return .globeNotFree }
        if !i.userEnabled                 { return .disabled }
        if !i.isRunning                   { return .tapDisabled }   // we wanted to start it but it did not come up
        if i.tapDisabled                  { return .tapDisabled }
        if i.secureInput                  { return .secureInput }
        return .active
    }
}

/// Swappable interception engine. v1 is EventTapEngine (CGEventTap, in the app target).
/// v2 (if Fn interception via the event tap turns out unreliable) would be DriverEngine (DriverKit), without rewriting the rest.
///
/// The engine only supplies discrete TriggerEvents and passes the fire decision outward;
/// all tap-vs-hold logic lives in TriggerStateMachine, switching lives in the delegate.

public protocol InterceptionEngineDelegate: AnyObject, Sendable {
    /// A clean trigger tap was recognized - time to switch the layout.
    func engineDidFire()
}

public enum EngineHealth: Equatable, Sendable, CaseIterable {
    case active
    case disabled           // interception turned off by the user (not an error)
    case needsLayouts       // fewer than 2 layouts enabled
    case noInputMonitoring
    case noAccessibility
    case tapDisabled
    case globeNotFree       // AppleFnUsageType != 0 with the Fn trigger
    case secureInput
}

public protocol InterceptionEngine: AnyObject {
    var health: EngineHealth { get }
    func start() throws
    func stop()
}

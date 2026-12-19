/// Single source of truth: which actions/blocks to show for a given state.
/// Both the menu and Settings render FROM this pure struct, which keeps them consistent.
/// Covered by tests so the states do not drift apart.

public struct UIActions: Equatable, Sendable {
    public var requestAccessibility = false
    public var needsLayoutsHint = false
    public var freeGlobe = false
}

public enum Presentation {
    public enum SettingsControl: Sendable {
        case switching, inputSources, accessibility, globe, retry
    }

    public static func settingsControl(for health: EngineHealth) -> SettingsControl {
        switch health {
        case .active, .disabled, .secureInput: .switching
        case .needsLayouts: .inputSources
        case .noAccessibility, .noInputMonitoring: .accessibility
        case .globeNotFree: .globe
        case .tapDisabled: .retry
        }
    }

    /// Problem states that need onboarding actions.
    /// .active and .disabled are NOT problems (turned off by the user is normal).
    public static func isProblem(_ health: EngineHealth) -> Bool {
        switch health {
        case .active, .disabled, .secureInput: return false   // secureInput is transient, not fixed by an action
        default: return true
        }
    }

    /// Whether the menu bar icon is visible. A hidden icon still appears on a problem
    /// (so the user sees the engine is broken) and when an update is found.
    /// Secure Input is not a problem (transient) and does not show the icon.
    public static func isMenuBarIconVisible(showIcon: Bool,
                                            health: EngineHealth,
                                            updatePending: Bool) -> Bool {
        showIcon || isProblem(health) || updatePending
    }

    public static func actions(health: EngineHealth,
                               hasInputMonitoring: Bool,
                               hasAccessibility: Bool) -> UIActions {
        var a = UIActions()
        guard isProblem(health) else { return a }   // .active / .disabled → nothing
        // We do not show Input Monitoring to the user: for a session tap Accessibility is enough
        // (once granted, ListenEvent access is satisfied on its own). hasInputMonitoring is ignored.
        a.requestAccessibility = !hasAccessibility
        a.needsLayoutsHint = (health == .needsLayouts)
        a.freeGlobe = (health == .globeNotFree)
        return a
    }
}

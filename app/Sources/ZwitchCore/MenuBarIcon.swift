/// Mapping of engine state → SF Symbol name for the menu bar icon.
/// Kept separate and covered by a validator test: an invalid symbol makes
/// the menu bar icon invisible ("nothing happens"), so every name
/// must exist in the system SF Symbols catalog.
public enum MenuBarIcon {
    /// `updatePending` - an update was found: in calm states (.active/.disabled)
    /// we show a keyboard with a badge; a problem (including secureInput) outranks an update.
    public static func symbolName(for health: EngineHealth, updatePending: Bool = false) -> String {
        switch health {
        case .active:
            return updatePending ? "keyboard.badge.ellipsis" : "keyboard.fill"
        case .disabled:
            return updatePending ? "keyboard.badge.ellipsis" : "keyboard"   // neutral: turned off by the user
        default:
            return "exclamationmark.triangle.fill"   // valid warning symbol
        }
    }
}

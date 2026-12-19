/// Compact representation of the current input source, independent of the UI language.
public struct LayoutIndicator: Identifiable, Equatable, Sendable {
    public let id: String
    public let text: String
    public let filled: Bool
    public let name: String

    public init(sourceID: String, language: String?, asciiCapable: Bool, localizedName: String? = nil) {
        id = sourceID
        filled = !asciiCapable
        let code = (language ?? "").prefix { $0 != "-" && $0 != "_" }.lowercased()
        switch sourceID {
        case "com.apple.keylayout.ABC": text = "A"
        case "com.apple.keylayout.RussianWin": text = Strings.russianLayout + "▾"
        default:
            if code == "ru" {
                text = Strings.russianLayout
            } else if !code.isEmpty {
                text = code.prefix(3).uppercased()
            } else {
                text = sourceID.split(separator: ".").last?.prefix(2).uppercased() ?? "?"
            }
        }
        name = localizedName ?? text
    }
}

/// Mapping of engine state → SF Symbol name for the menu bar icon.
/// Kept separate and covered by a validator test: an invalid symbol makes
/// the menu bar icon invisible ("nothing happens"), so every name
/// must exist in the system SF Symbols catalog.
public enum MenuBarIcon {
    public enum Badge: Sendable { case warning, update }

    /// Keep the menu usable when switching is disabled. Warnings remain at full strength.
    public static func opacity(for health: EngineHealth) -> Double {
        health == .disabled ? 0.5 : 1
    }

    /// Problems and Secure Input outrank an update in either display style.
    public static func badge(for health: EngineHealth, updatePending: Bool) -> Badge? {
        switch health {
        case .active, .disabled: return updatePending ? .update : nil
        default: return .warning
        }
    }

    public static func symbolName(for health: EngineHealth, updatePending: Bool = false) -> String {
        switch badge(for: health, updatePending: updatePending) {
        case .warning: return "exclamationmark.triangle.fill"
        case .update: return "keyboard.badge.ellipsis"
        case nil: return health == .active ? "keyboard.fill" : "keyboard"
        }
    }
}

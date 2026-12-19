/// User config. Layouts are no longer stored - we cycle through the system's
/// enabled ones (see InputSourceSwitcher). Pure model (Core), no AppKit.

public enum TriggerKind: String, Sendable, CaseIterable, Codable {
    case fn, capsLock, rightCommand
}

public enum AppLanguage: String, Sendable, CaseIterable, Codable {
    case en, ru, system
}

public struct ZwitchConfig: Sendable, Codable, Equatable {
    public var trigger: TriggerKind
    public var language: AppLanguage
    public var launchAtLogin: Bool
    /// Show the icon in the menu bar. On a problem/update the icon still appears (see Presentation).
    public var showMenuBarIcon: Bool
    public var showCurrentLayout: Bool
    /// Only the extra commands are optional. The menu always starts with the source picker.
    public var showInputMenu: Bool
    public var showInputSourceName: Bool
    public var correctWithDoubleShift = false

    /// If a hidden icon reappears for a warning or update, show the status symbol.
    public var showsLayoutIndicator: Bool { showMenuBarIcon && showCurrentLayout }
    public var showsInputMenuExtras: Bool { showMenuBarIcon && showInputMenu }
    public var showsInputSourceName: Bool { showsInputMenuExtras && showInputSourceName }

    public init(trigger: TriggerKind = .fn,
                language: AppLanguage = .en,
                launchAtLogin: Bool = false,
                showMenuBarIcon: Bool = true,
                showCurrentLayout: Bool = false,
                showInputMenu: Bool = false,
                showInputSourceName: Bool = false) {
        self.trigger = trigger
        self.language = language
        self.launchAtLogin = launchAtLogin
        self.showMenuBarIcon = showMenuBarIcon
        self.showCurrentLayout = showCurrentLayout
        self.showInputMenu = showInputMenu
        self.showInputSourceName = showInputSourceName
    }

    // backward compatibility with an old saved config (including the former layoutIDs)
    private enum CodingKeys: String, CodingKey {
        case correctWithDoubleShift
        case trigger, language, launchAtLogin, showMenuBarIcon, showCurrentLayout, showInputMenu, showInputSourceName
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trigger = try c.decodeIfPresent(TriggerKind.self, forKey: .trigger) ?? .fn
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .en
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
        showCurrentLayout = try c.decodeIfPresent(Bool.self, forKey: .showCurrentLayout) ?? false
        showInputMenu = try c.decodeIfPresent(Bool.self, forKey: .showInputMenu) ?? false
        showInputSourceName = try c.decodeIfPresent(Bool.self, forKey: .showInputSourceName) ?? false
        correctWithDoubleShift = try c.decodeIfPresent(Bool.self, forKey: .correctWithDoubleShift) ?? false
    }
}

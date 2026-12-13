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

    public init(trigger: TriggerKind = .fn,
                language: AppLanguage = .en,
                launchAtLogin: Bool = false,
                showMenuBarIcon: Bool = true) {
        self.trigger = trigger
        self.language = language
        self.launchAtLogin = launchAtLogin
        self.showMenuBarIcon = showMenuBarIcon
    }

    // backward compatibility with an old saved config (including the former layoutIDs)
    private enum CodingKeys: String, CodingKey { case trigger, language, launchAtLogin, showMenuBarIcon }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trigger = try c.decodeIfPresent(TriggerKind.self, forKey: .trigger) ?? .fn
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .en
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
    }
}

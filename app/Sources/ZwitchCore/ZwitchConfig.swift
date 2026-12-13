/// Пользовательский конфиг. Раскладки больше не хранятся — циклим по системным
/// включённым (см. InputSourceSwitcher). Чистая модель (Core), без AppKit.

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
    /// Показывать иконку в меню-баре. При проблеме/обновлении иконка всё равно появляется (см. Presentation).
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

    // обратная совместимость со старым сохранённым конфигом (в т.ч. с прежним layoutIDs)
    private enum CodingKeys: String, CodingKey { case trigger, language, launchAtLogin, showMenuBarIcon }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trigger = try c.decodeIfPresent(TriggerKind.self, forKey: .trigger) ?? .fn
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .en
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        showMenuBarIcon = try c.decodeIfPresent(Bool.self, forKey: .showMenuBarIcon) ?? true
    }
}

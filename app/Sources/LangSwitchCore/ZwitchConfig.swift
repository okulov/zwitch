/// Пользовательский конфиг: клавиша-триггер + упорядоченный список раскладок.
/// Чистая модель (Core), без зависимостей от Kit/AppKit.

public enum TriggerKind: String, Sendable, CaseIterable, Codable {
    case fn, capsLock, rightCommand
}

public enum AppLanguage: String, Sendable, CaseIterable, Codable {
    case en, ru, system
}

public struct ZwitchConfig: Sendable, Codable, Equatable {
    public var trigger: TriggerKind
    public var layoutIDs: [String]   // стабильные InputSourceID, порядок цикла
    public var language: AppLanguage
    public var launchAtLogin: Bool

    public init(trigger: TriggerKind = .fn,
                layoutIDs: [String] = [],
                language: AppLanguage = .en,
                launchAtLogin: Bool = false) {
        self.trigger = trigger
        self.layoutIDs = layoutIDs
        self.language = language
        self.launchAtLogin = launchAtLogin
    }

    // обратная совместимость со старым сохранённым конфигом без новых полей
    private enum CodingKeys: String, CodingKey { case trigger, layoutIDs, language, launchAtLogin }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trigger = try c.decodeIfPresent(TriggerKind.self, forKey: .trigger) ?? .fn
        layoutIDs = try c.decodeIfPresent([String].self, forKey: .layoutIDs) ?? []
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .en
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
    }
}

/// Сопоставление выбранных раскладок с реально включёнными в системе.
public enum LayoutSelection {
    public struct Result: Equatable, Sendable {
        public let layouts: [String]   // configured ∩ enabled, в порядке configured
        public let missing: [String]   // configured, которых больше нет среди enabled
    }

    public static func effective(configured: [String], enabled: [String]) -> Result {
        let enabledSet = Set(enabled)
        let layouts = configured.filter { enabledSet.contains($0) }
        let missing = configured.filter { !enabledSet.contains($0) }
        return Result(layouts: layouts, missing: missing)
    }
}

/// Пользовательский конфиг: клавиша-триггер + упорядоченный список раскладок.
/// Чистая модель (Core), без зависимостей от Kit/AppKit.

public enum TriggerKind: String, Sendable, CaseIterable, Codable {
    case fn, capsLock, rightCommand
}

public struct ZwitchConfig: Sendable, Codable, Equatable {
    public var trigger: TriggerKind
    public var layoutIDs: [String]   // стабильные InputSourceID, порядок цикла

    public init(trigger: TriggerKind = .fn, layoutIDs: [String] = []) {
        self.trigger = trigger
        self.layoutIDs = layoutIDs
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

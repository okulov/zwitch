/// Чистая логика выбора следующей раскладки в цикле, отдельно от TIS-вызова.
/// Хранит упорядоченный список стабильных InputSourceID (не локализованных имён).

public struct LayoutCycler: Sendable {
    public let sources: [String]

    public init(sources: [String]) {
        self.sources = sources
    }

    public func next(after current: String?) -> String? {
        guard !sources.isEmpty else { return nil }
        // nil или текущая не из списка → прыгаем в начало цикла
        guard let current, let idx = sources.firstIndex(of: current) else {
            return sources.first
        }
        return sources[(idx + 1) % sources.count]
    }
}

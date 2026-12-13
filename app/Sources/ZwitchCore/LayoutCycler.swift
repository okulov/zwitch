/// Pure logic for picking the next layout in the cycle, separate from the TIS call.
/// Holds an ordered list of stable InputSourceIDs (not localized names).

public struct LayoutCycler: Sendable {
    public let sources: [String]

    public init(sources: [String]) {
        self.sources = sources
    }

    public func next(after current: String?) -> String? {
        guard !sources.isEmpty else { return nil }
        // nil or the current one is not in the list → jump to the start of the cycle
        guard let current, let idx = sources.firstIndex(of: current) else {
            return sources.first
        }
        return sources[(idx + 1) % sources.count]
    }
}

/// Observes two taps of the same Shift. Never consumes modifier events.
public struct DoubleShift: Sendable {
    public enum Side: Sendable { case left, right }
    public enum Event: Sendable { case down(Side), up(Side), interrupted }

    private var down: (side: Side, time: UInt64)?
    private var first: (side: Side, time: UInt64)?

    public init() {}

    /// Monotonic milliseconds. No timer or delayed delivery of normal typing.
    public mutating func handle(_ event: Event, at now: UInt64) -> Bool {
        switch event {
        case let .down(side):
            guard down == nil else { self = DoubleShift(); return false }
            down = (side, now)
        case let .up(side):
            defer { down = nil }
            guard let down, down.side == side, now &- down.time <= 250 else {
                first = nil
                return false
            }
            if let first, first.side == side, now &- first.time <= 400 {
                self.first = nil
                return true
            }
            first = (side, now)
        case .interrupted:
            self = DoubleShift()
        }
        return false
    }
}

import Testing
@testable import ZwitchCore

@Suite("LayoutCycler - picking the next layout")
struct LayoutCyclerTests {

    @Test("toggle of two: A→B")
    func toggleAtoB() {
        let c = LayoutCycler(sources: ["A", "B"])
        #expect(c.next(after: "A") == "B")
    }

    @Test("toggle of two: B→A")
    func toggleBtoA() {
        let c = LayoutCycler(sources: ["A", "B"])
        #expect(c.next(after: "B") == "A")
    }

    @Test("cycle of three: A→B→C→A")
    func cycleOfThree() {
        let c = LayoutCycler(sources: ["A", "B", "C"])
        #expect(c.next(after: "A") == "B")
        #expect(c.next(after: "B") == "C")
        #expect(c.next(after: "C") == "A")
    }

    @Test("current not in the list → jump to the start of the cycle")
    func currentNotInListJumpsToFirst() {
        let c = LayoutCycler(sources: ["A", "B"])
        #expect(c.next(after: "X") == "A")
    }

    @Test("nil current → first in the list")
    func nilCurrentReturnsFirst() {
        let c = LayoutCycler(sources: ["A", "B"])
        #expect(c.next(after: nil) == "A")
    }

    @Test("empty list → nil")
    func emptyReturnsNil() {
        let c = LayoutCycler(sources: [])
        #expect(c.next(after: "A") == nil)
    }

    @Test("single element → stays on it")
    func singleStays() {
        let c = LayoutCycler(sources: ["A"])
        #expect(c.next(after: "A") == "A")
    }
}

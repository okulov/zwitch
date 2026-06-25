import Testing
@testable import LangSwitchCore

@Suite("LayoutCycler — выбор следующей раскладки")
struct LayoutCyclerTests {

    @Test("toggle из двух: A→B")
    func toggleAtoB() {
        let c = LayoutCycler(sources: ["A", "B"])
        #expect(c.next(after: "A") == "B")
    }

    @Test("toggle из двух: B→A")
    func toggleBtoA() {
        let c = LayoutCycler(sources: ["A", "B"])
        #expect(c.next(after: "B") == "A")
    }

    @Test("цикл из трёх: A→B→C→A")
    func cycleOfThree() {
        let c = LayoutCycler(sources: ["A", "B", "C"])
        #expect(c.next(after: "A") == "B")
        #expect(c.next(after: "B") == "C")
        #expect(c.next(after: "C") == "A")
    }

    @Test("текущая не из списка → прыгаем в начало цикла")
    func currentNotInListJumpsToFirst() {
        let c = LayoutCycler(sources: ["A", "B"])
        #expect(c.next(after: "X") == "A")
    }

    @Test("nil текущая → первая в списке")
    func nilCurrentReturnsFirst() {
        let c = LayoutCycler(sources: ["A", "B"])
        #expect(c.next(after: nil) == "A")
    }

    @Test("пустой список → nil")
    func emptyReturnsNil() {
        let c = LayoutCycler(sources: [])
        #expect(c.next(after: "A") == nil)
    }

    @Test("один элемент → остаётся на нём")
    func singleStays() {
        let c = LayoutCycler(sources: ["A"])
        #expect(c.next(after: "A") == "A")
    }
}

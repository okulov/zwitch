import Testing
@testable import LangSwitchCore

@Suite("LayoutSelection — выбранные vs включённые")
struct LayoutSelectionTests {

    @Test("все выбранные доступны → они же, missing пусто")
    func allAvailable() {
        let r = LayoutSelection.effective(configured: ["A", "B"], enabled: ["A", "B", "C"])
        #expect(r.layouts == ["A", "B"])
        #expect(r.missing == [])
    }

    @Test("часть исчезла → отфильтровано + в missing")
    func someMissing() {
        let r = LayoutSelection.effective(configured: ["A", "X"], enabled: ["A", "B"])
        #expect(r.layouts == ["A"])
        #expect(r.missing == ["X"])
    }

    @Test("порядок configured сохраняется (не порядок enabled)")
    func orderPreserved() {
        let r = LayoutSelection.effective(configured: ["B", "A"], enabled: ["A", "B"])
        #expect(r.layouts == ["B", "A"])
    }

    @Test("пустой configured → пусто")
    func emptyConfigured() {
        let r = LayoutSelection.effective(configured: [], enabled: ["A", "B"])
        #expect(r.layouts == [])
        #expect(r.missing == [])
    }
}

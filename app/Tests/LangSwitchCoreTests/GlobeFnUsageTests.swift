import Testing
@testable import LangSwitchCore

@Suite("GlobeFnUsage — интерпретация AppleFnUsageType")
struct GlobeFnUsageTests {

    @Test("0 = Do Nothing (Globe свободен)")
    func zeroIsDoNothing() {
        #expect(GlobeFnUsage(rawValue: 0) == .doNothing)
        #expect(GlobeFnUsage(rawValue: 0).isFreeForTrigger == true)
    }

    @Test("не-0 = occupied, триггер не свободен")
    func nonZeroIsOccupied() {
        #expect(GlobeFnUsage(rawValue: 1) == .occupied(1))
        #expect(GlobeFnUsage(rawValue: 1).isFreeForTrigger == false)
        #expect(GlobeFnUsage(rawValue: 3) == .occupied(3))
        #expect(GlobeFnUsage(rawValue: 3).isFreeForTrigger == false)
    }
}

import Testing
@testable import ZwitchCore

@Suite("GlobeFnUsage - interpretation of AppleFnUsageType")
struct GlobeFnUsageTests {

    @Test("0 = Do Nothing (Globe is free)")
    func zeroIsDoNothing() {
        #expect(GlobeFnUsage(rawValue: 0) == .doNothing)
        #expect(GlobeFnUsage(rawValue: 0).isFreeForTrigger == true)
    }

    @Test("non-0 = occupied, the trigger is not free")
    func nonZeroIsOccupied() {
        #expect(GlobeFnUsage(rawValue: 1) == .occupied(1))
        #expect(GlobeFnUsage(rawValue: 1).isFreeForTrigger == false)
        #expect(GlobeFnUsage(rawValue: 3) == .occupied(3))
        #expect(GlobeFnUsage(rawValue: 3).isFreeForTrigger == false)
    }
}

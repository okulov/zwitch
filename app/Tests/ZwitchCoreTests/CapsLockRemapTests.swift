import Testing
@testable import ZwitchCore

@Suite("CapsLockRemap - merging UserKeyMapping")
struct CapsLockRemapTests {
    /// A foreign pair: Left Ctrl → Right Ctrl.
    let foreign = KeyMappingPair(src: 0x7000000E0, dst: 0x7000000E4)
    /// A pair with the same Src as ours: Caps Lock → Esc.
    /// A pair with the same Src as ours: Caps Lock → Left Ctrl.
    let capsToCtrl = KeyMappingPair(src: 0x700000039, dst: 0x7000000E0)
    let capsToEsc = KeyMappingPair(src: 0x700000039, dst: 0x700000029)

    @Test("empty list → only our pair") func addToEmpty() {
        #expect(CapsLockRemap.adding(to: []) == [KeyMappingPair(src: 0x700000039, dst: 0x70000006D)])
    }
    @Test("a foreign pair is kept on add") func addKeepsForeign() {
        #expect(CapsLockRemap.adding(to: [foreign]) == [foreign, CapsLockRemap.pair])
    }
    @Test("adding is idempotent") func addIdempotent() {
        #expect(CapsLockRemap.adding(to: CapsLockRemap.adding(to: [foreign])) == [foreign, CapsLockRemap.pair])
    }
    @Test("a pair with the same Src is replaced by ours") func addReplacesSameSrc() {
        #expect(CapsLockRemap.adding(to: [capsToEsc, foreign]) == [foreign, CapsLockRemap.pair])
    }
    @Test("removal only removes our pair") func removeOnlyOurs() {
        #expect(CapsLockRemap.removing(from: [foreign, CapsLockRemap.pair]) == [foreign])
    }
    @Test("removal without our pair changes nothing") func removeNoop() {
        #expect(CapsLockRemap.removing(from: [foreign, capsToEsc]) == [foreign, capsToEsc])
    }
    @Test("active only with the Caps trigger, a running engine and no Secure Input") func shouldBeActive() {
        #expect(CapsLockRemap.shouldBeActive(trigger: .capsLock, engineRunning: true, secureInput: false))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .capsLock, engineRunning: true, secureInput: true))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .capsLock, engineRunning: false, secureInput: false))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .fn, engineRunning: true, secureInput: false))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .rightCommand, engineRunning: true, secureInput: false))
    }

    // MARK: ownership ("boot-A" = current boot, "boot-B" = another one)

    @Test("planApply on an empty list: our pair, nothing replaced") func planApplyEmpty() throws {
        let plan = try #require(CapsLockRemap.planApply(existing: [], bootSession: "boot-A"))
        #expect(plan.mappings == [CapsLockRemap.pair])
        #expect(plan.ownership == RemapOwnership(bootSession: "boot-A", replaced: nil))
    }
    @Test("planApply: a foreign identical pair - nothing to write") func planApplyForeignIdentical() {
        #expect(CapsLockRemap.planApply(existing: [foreign, CapsLockRemap.pair], bootSession: "boot-A") == nil)
    }
    @Test("planApply remembers the replaced pair with the same Src") func planApplyRemembersReplaced() throws {
        let plan = try #require(CapsLockRemap.planApply(existing: [capsToEsc, foreign], bootSession: "boot-A"))
        #expect(plan.mappings == [foreign, CapsLockRemap.pair])
        #expect(plan.ownership.replaced == capsToEsc)
    }
    @Test("planRemove without ownership does not write") func planRemoveNoOwnership() {
        #expect(CapsLockRemap.planRemove(existing: [CapsLockRemap.pair], ownership: nil, bootSession: "boot-A") == nil)
    }
    @Test("planRemove with ownership from another boot does not write") func planRemoveOtherBoot() {
        let o = RemapOwnership(bootSession: "boot-B", replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [CapsLockRemap.pair], ownership: o, bootSession: "boot-A") == nil)
    }
    @Test("planRemove restores the replaced pair") func planRemoveRestoresReplaced() {
        let o = RemapOwnership(bootSession: "boot-A", replaced: capsToEsc)
        #expect(CapsLockRemap.planRemove(existing: [foreign, CapsLockRemap.pair], ownership: o, bootSession: "boot-A") == [foreign, capsToEsc])
    }
    @Test("planRemove without a replaced pair just removes ours") func planRemoveNoReplaced() {
        let o = RemapOwnership(bootSession: "boot-A", replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [foreign, CapsLockRemap.pair], ownership: o, bootSession: "boot-A") == [foreign])
    }
    @Test("planRemove when our pair is already gone does not write") func planRemoveAbsent() {
        let o = RemapOwnership(bootSession: "boot-A", replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [foreign], ownership: o, bootSession: "boot-A") == nil)
    }
    @Test("planRemove does not restore the replaced pair if Src is already taken") func planRemoveSrcOccupied() {
        let o = RemapOwnership(bootSession: "boot-A", replaced: capsToEsc)
        #expect(CapsLockRemap.planRemove(existing: [capsToCtrl, CapsLockRemap.pair], ownership: o, bootSession: "boot-A") == [capsToCtrl])
    }
}

import Testing
@testable import ZwitchCore

@Suite("CapsLockRemap — слияние UserKeyMapping")
struct CapsLockRemapTests {
    /// Чужая пара: Left Ctrl → Right Ctrl.
    let foreign = KeyMappingPair(src: 0x7000000E0, dst: 0x7000000E4)
    /// Пара с тем же Src, что у нашей: Caps Lock → Esc.
    /// Пара с тем же Src, что у нашей: Caps Lock → Left Ctrl.
    let capsToCtrl = KeyMappingPair(src: 0x700000039, dst: 0x7000000E0)
    let capsToEsc = KeyMappingPair(src: 0x700000039, dst: 0x700000029)

    @Test("пустой список → только наша пара") func addToEmpty() {
        #expect(CapsLockRemap.adding(to: []) == [KeyMappingPair(src: 0x700000039, dst: 0x70000006D)])
    }
    @Test("чужая пара сохраняется при добавлении") func addKeepsForeign() {
        #expect(CapsLockRemap.adding(to: [foreign]) == [foreign, CapsLockRemap.pair])
    }
    @Test("добавление идемпотентно") func addIdempotent() {
        #expect(CapsLockRemap.adding(to: CapsLockRemap.adding(to: [foreign])) == [foreign, CapsLockRemap.pair])
    }
    @Test("пара с тем же Src заменяется нашей") func addReplacesSameSrc() {
        #expect(CapsLockRemap.adding(to: [capsToEsc, foreign]) == [foreign, CapsLockRemap.pair])
    }
    @Test("снятие убирает только нашу пару") func removeOnlyOurs() {
        #expect(CapsLockRemap.removing(from: [foreign, CapsLockRemap.pair]) == [foreign])
    }
    @Test("снятие без нашей пары ничего не меняет") func removeNoop() {
        #expect(CapsLockRemap.removing(from: [foreign, capsToEsc]) == [foreign, capsToEsc])
    }
    @Test("активно только при Caps-триггере, запущенном движке и без Secure Input") func shouldBeActive() {
        #expect(CapsLockRemap.shouldBeActive(trigger: .capsLock, engineRunning: true, secureInput: false))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .capsLock, engineRunning: true, secureInput: true))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .capsLock, engineRunning: false, secureInput: false))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .fn, engineRunning: true, secureInput: false))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .rightCommand, engineRunning: true, secureInput: false))
    }

    // MARK: владение ("boot-A" = текущая загрузка, "boot-B" = другая)

    @Test("planApply на пустом списке: наша пара, ничего не заменено") func planApplyEmpty() throws {
        let plan = try #require(CapsLockRemap.planApply(existing: [], bootSession: "boot-A"))
        #expect(plan.mappings == [CapsLockRemap.pair])
        #expect(plan.ownership == RemapOwnership(bootSession: "boot-A", replaced: nil))
    }
    @Test("planApply: чужая идентичная пара — писать нечего") func planApplyForeignIdentical() {
        #expect(CapsLockRemap.planApply(existing: [foreign, CapsLockRemap.pair], bootSession: "boot-A") == nil)
    }
    @Test("planApply запоминает заменённую пару с тем же Src") func planApplyRemembersReplaced() throws {
        let plan = try #require(CapsLockRemap.planApply(existing: [capsToEsc, foreign], bootSession: "boot-A"))
        #expect(plan.mappings == [foreign, CapsLockRemap.pair])
        #expect(plan.ownership.replaced == capsToEsc)
    }
    @Test("planRemove без владения не пишет") func planRemoveNoOwnership() {
        #expect(CapsLockRemap.planRemove(existing: [CapsLockRemap.pair], ownership: nil, bootSession: "boot-A") == nil)
    }
    @Test("planRemove с владением другой загрузки не пишет") func planRemoveOtherBoot() {
        let o = RemapOwnership(bootSession: "boot-B", replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [CapsLockRemap.pair], ownership: o, bootSession: "boot-A") == nil)
    }
    @Test("planRemove возвращает заменённую пару") func planRemoveRestoresReplaced() {
        let o = RemapOwnership(bootSession: "boot-A", replaced: capsToEsc)
        #expect(CapsLockRemap.planRemove(existing: [foreign, CapsLockRemap.pair], ownership: o, bootSession: "boot-A") == [foreign, capsToEsc])
    }
    @Test("planRemove без заменённой пары просто снимает нашу") func planRemoveNoReplaced() {
        let o = RemapOwnership(bootSession: "boot-A", replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [foreign, CapsLockRemap.pair], ownership: o, bootSession: "boot-A") == [foreign])
    }
    @Test("planRemove, когда нашей пары уже нет, не пишет") func planRemoveAbsent() {
        let o = RemapOwnership(bootSession: "boot-A", replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [foreign], ownership: o, bootSession: "boot-A") == nil)
    }
    @Test("planRemove не возвращает заменённую пару, если Src уже занят") func planRemoveSrcOccupied() {
        let o = RemapOwnership(bootSession: "boot-A", replaced: capsToEsc)
        #expect(CapsLockRemap.planRemove(existing: [capsToCtrl, CapsLockRemap.pair], ownership: o, bootSession: "boot-A") == [capsToCtrl])
    }
}

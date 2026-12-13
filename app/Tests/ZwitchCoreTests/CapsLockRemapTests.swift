import Testing
@testable import ZwitchCore

@Suite("CapsLockRemap — слияние UserKeyMapping")
struct CapsLockRemapTests {
    /// Чужая пара: Left Ctrl → Right Ctrl.
    let foreign = KeyMappingPair(src: 0x7000000E0, dst: 0x7000000E4)
    /// Пара с тем же Src, что у нашей: Caps Lock → Esc.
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

    // MARK: владение (bootTime 100 = текущая загрузка, 200 = другая)

    @Test("planApply на пустом списке: наша пара, ничего не заменено") func planApplyEmpty() throws {
        let plan = try #require(CapsLockRemap.planApply(existing: [], bootTime: 100))
        #expect(plan.mappings == [CapsLockRemap.pair])
        #expect(plan.ownership == RemapOwnership(bootTime: 100, replaced: nil))
    }
    @Test("planApply: чужая идентичная пара — писать нечего") func planApplyForeignIdentical() {
        #expect(CapsLockRemap.planApply(existing: [foreign, CapsLockRemap.pair], bootTime: 100) == nil)
    }
    @Test("planApply запоминает заменённую пару с тем же Src") func planApplyRemembersReplaced() throws {
        let plan = try #require(CapsLockRemap.planApply(existing: [capsToEsc, foreign], bootTime: 100))
        #expect(plan.mappings == [foreign, CapsLockRemap.pair])
        #expect(plan.ownership.replaced == capsToEsc)
    }
    @Test("planRemove без владения не пишет") func planRemoveNoOwnership() {
        #expect(CapsLockRemap.planRemove(existing: [CapsLockRemap.pair], ownership: nil, bootTime: 100) == nil)
    }
    @Test("planRemove с владением другой загрузки не пишет") func planRemoveOtherBoot() {
        let o = RemapOwnership(bootTime: 200, replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [CapsLockRemap.pair], ownership: o, bootTime: 100) == nil)
    }
    @Test("planRemove возвращает заменённую пару") func planRemoveRestoresReplaced() {
        let o = RemapOwnership(bootTime: 100, replaced: capsToEsc)
        #expect(CapsLockRemap.planRemove(existing: [foreign, CapsLockRemap.pair], ownership: o, bootTime: 100) == [foreign, capsToEsc])
    }
    @Test("planRemove без заменённой пары просто снимает нашу") func planRemoveNoReplaced() {
        let o = RemapOwnership(bootTime: 100, replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [foreign, CapsLockRemap.pair], ownership: o, bootTime: 100) == [foreign])
    }
    @Test("planRemove, когда нашей пары уже нет, не пишет") func planRemoveAbsent() {
        let o = RemapOwnership(bootTime: 100, replaced: nil)
        #expect(CapsLockRemap.planRemove(existing: [foreign], ownership: o, bootTime: 100) == nil)
    }
}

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
    @Test("активно только при Caps-триггере и запущенном движке") func shouldBeActive() {
        #expect(CapsLockRemap.shouldBeActive(trigger: .capsLock, engineRunning: true))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .capsLock, engineRunning: false))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .fn, engineRunning: true))
        #expect(!CapsLockRemap.shouldBeActive(trigger: .rightCommand, engineRunning: true))
    }
}

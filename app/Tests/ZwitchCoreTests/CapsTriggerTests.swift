import Testing
@testable import ZwitchCore

@Suite("CapsTrigger — события переназначенного Caps Lock")
struct CapsTriggerTests {
    @Test("нажатие F18 → переключить и подавить") func keyDownFires() {
        #expect(CapsTrigger.decide(kind: .keyDown, keyCode: 79, isAutorepeat: false) == TriggerDecision(fire: true, suppress: true))
    }
    @Test("автоповтор F18 подавляется без переключения") func autorepeatSuppressedNoFire() {
        #expect(CapsTrigger.decide(kind: .keyDown, keyCode: 79, isAutorepeat: true) == TriggerDecision(fire: false, suppress: true))
    }
    @Test("отпускание F18 подавляется без переключения") func keyUpSuppressed() {
        #expect(CapsTrigger.decide(kind: .keyUp, keyCode: 79, isAutorepeat: false) == TriggerDecision(fire: false, suppress: true))
    }
    @Test("другие клавиши проходят") func otherKeysPass() {
        #expect(CapsTrigger.decide(kind: .keyDown, keyCode: 0, isAutorepeat: false) == .pass)
        #expect(CapsTrigger.decide(kind: .keyUp, keyCode: 0, isAutorepeat: false) == .pass)
    }
    @Test("flagsChanged настоящего Caps Lock проходит (назначение не встало)") func flagsChangedCapsPasses() {
        #expect(CapsTrigger.decide(kind: .flagsChanged, keyCode: 57, isAutorepeat: false) == .pass)
    }
    @Test("keyCode F18 в flagsChanged/other проходит") func nonKeyEventsPass() {
        #expect(CapsTrigger.decide(kind: .flagsChanged, keyCode: 79, isAutorepeat: false) == .pass)
        #expect(CapsTrigger.decide(kind: .other, keyCode: 79, isAutorepeat: false) == .pass)
    }
}

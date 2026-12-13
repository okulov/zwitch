import Testing
@testable import ZwitchCore

@Suite("CapsTrigger - events of the remapped Caps Lock")
struct CapsTriggerTests {
    @Test("F18 press → switch and suppress") func keyDownFires() {
        #expect(CapsTrigger.decide(kind: .keyDown, keyCode: 79, isAutorepeat: false) == TriggerDecision(fire: true, suppress: true))
    }
    @Test("F18 autorepeat is suppressed without switching") func autorepeatSuppressedNoFire() {
        #expect(CapsTrigger.decide(kind: .keyDown, keyCode: 79, isAutorepeat: true) == TriggerDecision(fire: false, suppress: true))
    }
    @Test("F18 release is suppressed without switching") func keyUpSuppressed() {
        #expect(CapsTrigger.decide(kind: .keyUp, keyCode: 79, isAutorepeat: false) == TriggerDecision(fire: false, suppress: true))
    }
    @Test("other keys pass through") func otherKeysPass() {
        #expect(CapsTrigger.decide(kind: .keyDown, keyCode: 0, isAutorepeat: false) == .pass)
        #expect(CapsTrigger.decide(kind: .keyUp, keyCode: 0, isAutorepeat: false) == .pass)
    }
    @Test("flagsChanged of a real Caps Lock passes through (remap did not take effect)") func flagsChangedCapsPasses() {
        #expect(CapsTrigger.decide(kind: .flagsChanged, keyCode: 57, isAutorepeat: false) == .pass)
    }
    @Test("F18 keyCode in flagsChanged/other passes through") func nonKeyEventsPass() {
        #expect(CapsTrigger.decide(kind: .flagsChanged, keyCode: 79, isAutorepeat: false) == .pass)
        #expect(CapsTrigger.decide(kind: .other, keyCode: 79, isAutorepeat: false) == .pass)
    }
}

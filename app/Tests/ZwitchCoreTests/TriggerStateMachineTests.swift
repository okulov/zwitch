import Testing
@testable import ZwitchCore

@Suite("TriggerStateMachine — tap-vs-hold (ported)")
struct TriggerStateMachineTests {

    @Test("clean tap: down → up fires on UP")
    func cleanTapFiresOnUp() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerUp) == .fire)
    }

    @Test("Fn+key: another key cancels, up does not fire")
    func otherKeyDisqualifies() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.otherKey) == .none)
        #expect(sm.handle(.triggerUp) == .none)
    }

    @Test("hold: the timeout cancels the tap")
    func timeoutDisqualifies() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.timeout) == .none)
        #expect(sm.handle(.triggerUp) == .none)
    }

    @Test("stray up without down does nothing")
    func strayUpDoesNothing() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerUp) == .none)
    }

    @Test("after a chord a new clean tap fires again")
    func newTapAfterChordFires() {
        var sm = TriggerStateMachine()
        _ = sm.handle(.triggerDown)
        _ = sm.handle(.otherKey)
        _ = sm.handle(.triggerUp)
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerUp) == .fire)
    }

    @Test("autorepeat down while pending does not break the tap")
    func repeatedDownStaysPending() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerUp) == .fire)
    }

    @Test("disqualified stays disqualified on a repeated down (no false fire)")
    func disqualifiedStaysDisqualifiedOnRepeatDown() {
        var sm = TriggerStateMachine()
        _ = sm.handle(.triggerDown)
        _ = sm.handle(.otherKey)            // → disqualified
        #expect(sm.handle(.triggerDown) == .none)   // spurious repeat after recreate
        #expect(sm.handle(.triggerUp) == .none)     // must NOT fire
    }

    @Test("reset clears pending - a stray up after reset does not fire")
    func resetClearsPending() {
        var sm = TriggerStateMachine()
        _ = sm.handle(.triggerDown)         // pending
        sm.reset()                          // lifecycle boundary (recreate tap)
        #expect(sm.handle(.triggerUp) == .none)     // no stale fire
        // and a fresh cycle works again
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerUp) == .fire)
    }
}

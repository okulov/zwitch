import Testing
@testable import LangSwitchCore

@Suite("TriggerStateMachine — tap-vs-hold (ported)")
struct TriggerStateMachineTests {

    @Test("чистый tap: down → up стреляет на UP")
    func cleanTapFiresOnUp() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerUp) == .fire)
    }

    @Test("Fn+клавиша: другая клавиша отменяет, up не стреляет")
    func otherKeyDisqualifies() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.otherKey) == .none)
        #expect(sm.handle(.triggerUp) == .none)
    }

    @Test("удержание: таймаут отменяет tap")
    func timeoutDisqualifies() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.timeout) == .none)
        #expect(sm.handle(.triggerUp) == .none)
    }

    @Test("шальной up без down ничего не делает")
    func strayUpDoesNothing() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerUp) == .none)
    }

    @Test("после chord новый чистый tap снова стреляет")
    func newTapAfterChordFires() {
        var sm = TriggerStateMachine()
        _ = sm.handle(.triggerDown)
        _ = sm.handle(.otherKey)
        _ = sm.handle(.triggerUp)
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerUp) == .fire)
    }

    @Test("autorepeat down в pending не ломает tap")
    func repeatedDownStaysPending() {
        var sm = TriggerStateMachine()
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerUp) == .fire)
    }

    @Test("disqualified остаётся disqualified при повторном down (нет ложного fire)")
    func disqualifiedStaysDisqualifiedOnRepeatDown() {
        var sm = TriggerStateMachine()
        _ = sm.handle(.triggerDown)
        _ = sm.handle(.otherKey)            // → disqualified
        #expect(sm.handle(.triggerDown) == .none)   // спурьезный repeat после recreate
        #expect(sm.handle(.triggerUp) == .none)     // НЕ должно стрелять
    }

    @Test("reset сбрасывает pending — шальной up после reset не стреляет")
    func resetClearsPending() {
        var sm = TriggerStateMachine()
        _ = sm.handle(.triggerDown)         // pending
        sm.reset()                          // lifecycle boundary (recreate tap)
        #expect(sm.handle(.triggerUp) == .none)     // нет stale fire
        // и свежий цикл снова работает
        #expect(sm.handle(.triggerDown) == .none)
        #expect(sm.handle(.triggerUp) == .fire)
    }
}

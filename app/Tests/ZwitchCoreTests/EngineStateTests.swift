import Testing
@testable import ZwitchCore

@Suite("EngineState - health + shouldRun (regression lock of the state)")
struct EngineStateTests {

    // convenient constructor: "all good, running"
    func ok(hasAX: Bool = true, layouts: Int = 2, fn: Bool = true, globeFree: Bool = true,
            userEnabled: Bool = true, running: Bool = true, tapDisabled: Bool = false,
            secure: Bool = false) -> EngineInputs {
        EngineInputs(hasAccessibility: hasAX, layoutCount: layouts, triggerIsFn: fn,
                     globeFree: globeFree, userEnabled: userEnabled, isRunning: running,
                     tapDisabled: tapDisabled, secureInput: secure)
    }

    @Test("all ok and running → active, should run")
    func activeRunning() {
        let i = ok()
        #expect(EngineState.health(i) == .active)
        #expect(EngineState.shouldRun(i) == true)
        #expect(EngineState.isBlocked(i) == false)
    }

    @Test("no Accessibility → noAccessibility, blocker, do not start")
    func noAX() {
        let i = ok(hasAX: false, running: false)
        #expect(EngineState.health(i) == .noAccessibility)
        #expect(EngineState.shouldRun(i) == false)
    }

    @Test("<2 layouts → needsLayouts, blocker")
    func fewLayouts() {
        let i = ok(layouts: 1, running: false)
        #expect(EngineState.health(i) == .needsLayouts)
        #expect(EngineState.shouldRun(i) == false)
    }

    @Test("restoring a second layout resumes switching only if the user left it enabled")
    func layoutListChanges() {
        for enabled in [true, false] {
            var inputs = ok(userEnabled: enabled, running: enabled)
            inputs.layoutCount = 1
            #expect(EngineState.health(inputs) == .needsLayouts)
            #expect(!EngineState.shouldRun(inputs))
            inputs.isRunning = false
            inputs.layoutCount = 2
            #expect(EngineState.shouldRun(inputs) == enabled)
            inputs.isRunning = EngineState.shouldRun(inputs)
            #expect(EngineState.health(inputs) == (enabled ? .active : .disabled))
        }
    }

    @Test("Fn + Globe taken → globeNotFree, blocker (do not conflict with the native one)")
    func fnGlobeOccupied() {
        let i = ok(fn: true, globeFree: false, running: false)
        #expect(EngineState.health(i) == .globeNotFree)
        #expect(EngineState.shouldRun(i) == false)
        #expect(EngineState.isBlocked(i) == true)
    }

    @Test("non-Fn trigger + Globe taken → Globe is NOT a blocker")
    func capsGlobeOccupiedNotBlocked() {
        let i = ok(fn: false, globeFree: false)
        #expect(EngineState.isBlocked(i) == false)
        #expect(EngineState.health(i) == .active)
    }

    @Test("turned off by the user → disabled, do not start (even without blockers)")
    func userDisabled() {
        let i = ok(userEnabled: false, running: false)
        #expect(EngineState.health(i) == .disabled)
        #expect(EngineState.shouldRun(i) == false)
    }

    @Test("wanted to start, no blocker, but not running → tapDisabled (start failed)")
    func startFailed() {
        let i = ok(userEnabled: true, running: false)
        #expect(EngineState.health(i) == .tapDisabled)
    }

    @Test("running + system disabled the tap → tapDisabled")
    func systemTapDisabled() {
        let i = ok(tapDisabled: true)
        #expect(EngineState.health(i) == .tapDisabled)
    }

    @Test("running + Secure Input → secureInput, but the engine should stay running")
    func secureInputRunning() {
        let i = ok(secure: true)
        #expect(EngineState.health(i) == .secureInput)
        #expect(EngineState.shouldRun(i) == true)   // secure input is transient, we do not remove interception
    }

    @Test("a blocker outranks a manual off (we show the reason)")
    func blockerBeatsDisabled() {
        let i = ok(hasAX: false, userEnabled: false, running: false)
        #expect(EngineState.health(i) == .noAccessibility)
    }
}

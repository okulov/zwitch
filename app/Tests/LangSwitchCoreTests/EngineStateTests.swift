import Testing
@testable import LangSwitchCore

@Suite("EngineState — health + shouldRun (регрессионный замок состояния)")
struct EngineStateTests {

    // удобный конструктор «всё хорошо, работает»
    func ok(hasAX: Bool = true, layouts: Int = 2, fn: Bool = true, globeFree: Bool = true,
            userEnabled: Bool = true, running: Bool = true, tapDisabled: Bool = false,
            secure: Bool = false) -> EngineInputs {
        EngineInputs(hasAccessibility: hasAX, layoutCount: layouts, triggerIsFn: fn,
                     globeFree: globeFree, userEnabled: userEnabled, isRunning: running,
                     tapDisabled: tapDisabled, secureInput: secure)
    }

    @Test("всё ок и запущено → active, должен работать")
    func activeRunning() {
        let i = ok()
        #expect(EngineState.health(i) == .active)
        #expect(EngineState.shouldRun(i) == true)
        #expect(EngineState.isBlocked(i) == false)
    }

    @Test("нет Accessibility → noAccessibility, блокер, не запускать")
    func noAX() {
        let i = ok(hasAX: false, running: false)
        #expect(EngineState.health(i) == .noAccessibility)
        #expect(EngineState.shouldRun(i) == false)
    }

    @Test("<2 раскладок → needsLayouts, блокер")
    func fewLayouts() {
        let i = ok(layouts: 1, running: false)
        #expect(EngineState.health(i) == .needsLayouts)
        #expect(EngineState.shouldRun(i) == false)
    }

    @Test("Fn + Globe занят → globeNotFree, блокер (не конфликтуем с нативным)")
    func fnGlobeOccupied() {
        let i = ok(fn: true, globeFree: false, running: false)
        #expect(EngineState.health(i) == .globeNotFree)
        #expect(EngineState.shouldRun(i) == false)
        #expect(EngineState.isBlocked(i) == true)
    }

    @Test("не-Fn триггер + Globe занят → Globe НЕ блокер")
    func capsGlobeOccupiedNotBlocked() {
        let i = ok(fn: false, globeFree: false)
        #expect(EngineState.isBlocked(i) == false)
        #expect(EngineState.health(i) == .active)
    }

    @Test("выключено пользователем → disabled, не запускать (даже без блокеров)")
    func userDisabled() {
        let i = ok(userEnabled: false, running: false)
        #expect(EngineState.health(i) == .disabled)
        #expect(EngineState.shouldRun(i) == false)
    }

    @Test("хотели запустить, нет блокера, но не запущено → tapDisabled (старт не удался)")
    func startFailed() {
        let i = ok(userEnabled: true, running: false)
        #expect(EngineState.health(i) == .tapDisabled)
    }

    @Test("запущено + система отключила tap → tapDisabled")
    func systemTapDisabled() {
        let i = ok(tapDisabled: true)
        #expect(EngineState.health(i) == .tapDisabled)
    }

    @Test("запущено + Secure Input → secureInput, но движок должен оставаться запущенным")
    func secureInputRunning() {
        let i = ok(secure: true)
        #expect(EngineState.health(i) == .secureInput)
        #expect(EngineState.shouldRun(i) == true)   // secure input транзиентен, не снимаем перехват
    }

    @Test("блокер важнее ручного выключения (показываем причину)")
    func blockerBeatsDisabled() {
        let i = ok(hasAX: false, userEnabled: false, running: false)
        #expect(EngineState.health(i) == .noAccessibility)
    }
}

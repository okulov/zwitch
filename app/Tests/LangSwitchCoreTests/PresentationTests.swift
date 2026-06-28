import Testing
@testable import LangSwitchCore

@Suite("Presentation — какие действия показывать")
struct PresentationTests {

    @Test("active: онбординг-действий нет")
    func activeShowsNothing() {
        let a = Presentation.actions(health: .active, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a == UIActions())
        #expect(Presentation.isProblem(.active) == false)
    }

    @Test("disabled (выключено юзером): онбординг-действий нет — НЕ ошибка")
    func disabledShowsNothing() {
        let a = Presentation.actions(health: .disabled, hasInputMonitoring: false, hasAccessibility: false)
        #expect(a == UIActions())
        #expect(Presentation.isProblem(.disabled) == false)
    }

    @Test("noInputMonitoring → запрос IM + check, без запроса AX")
    func noInputMonitoring() {
        let a = Presentation.actions(health: .noInputMonitoring, hasInputMonitoring: false, hasAccessibility: true)
        #expect(a.requestInputMonitoring == true)
        #expect(a.requestAccessibility == false)
        #expect(a.checkAndEnable == true)
    }

    @Test("noAccessibility → запрос AX + check")
    func noAccessibility() {
        let a = Presentation.actions(health: .noAccessibility, hasInputMonitoring: true, hasAccessibility: false)
        #expect(a.requestAccessibility == true)
        #expect(a.requestInputMonitoring == false)
        #expect(a.checkAndEnable == true)
    }

    @Test("needsLayouts → подсказка про раскладки + check")
    func needsLayouts() {
        let a = Presentation.actions(health: .needsLayouts, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a.needsLayoutsHint == true)
        #expect(a.checkAndEnable == true)
    }

    @Test("secureInput → транзиентно, не проблема, без действий")
    func secureInputIsTransient() {
        #expect(Presentation.isProblem(.secureInput) == false)
        let a = Presentation.actions(health: .secureInput, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a == UIActions())
    }

    @Test("globeNotFree → только освободить Globe, без check-and-enable")
    func globeNotFree() {
        let a = Presentation.actions(health: .globeNotFree, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a.freeGlobe == true)
        #expect(a.checkAndEnable == false)   // уже работает, переподключать не надо
    }
}

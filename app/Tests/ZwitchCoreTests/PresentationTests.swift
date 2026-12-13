import Testing
@testable import ZwitchCore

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

    @Test("noAccessibility → запрос AX + check")
    func noAccessibility() {
        let a = Presentation.actions(health: .noAccessibility, hasInputMonitoring: false, hasAccessibility: false)
        #expect(a.requestAccessibility == true)
    }

    @Test("needsLayouts → подсказка про раскладки + check")
    func needsLayouts() {
        let a = Presentation.actions(health: .needsLayouts, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a.needsLayoutsHint == true)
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
    }

    private func hidden(_ h: EngineHealth, pending: Bool = false) -> Bool {
        Presentation.isMenuBarIconVisible(showIcon: false, health: h, updatePending: pending)
    }

    @Test("скрытая иконка: спокойные состояния её не показывают")
    func hiddenIconCalmStatesStayHidden() {
        #expect(!hidden(.active)); #expect(!hidden(.disabled)); #expect(!hidden(.secureInput))
    }

    @Test("скрытая иконка: проблема показывает")
    func hiddenIconProblemsShow() {
        for h in [EngineHealth.noAccessibility, .needsLayouts, .globeNotFree, .tapDisabled, .noInputMonitoring] {
            #expect(hidden(h), "\(h) должен показать иконку")
        }
    }

    @Test("скрытая иконка: найденное обновление показывает при любом состоянии движка, включая Secure Input")
    func hiddenIconUpdateShows() {
        for h in EngineHealth.allCases {
            #expect(hidden(h, pending: true), "\(h) с ожидающим обновлением должен показать иконку")
        }
    }

    @Test("включённая иконка видна всегда")
    func shownIconAlwaysVisible() {
        for h in EngineHealth.allCases { for p in [false, true] {
            #expect(Presentation.isMenuBarIconVisible(showIcon: true, health: h, updatePending: p))
        } }
    }
}

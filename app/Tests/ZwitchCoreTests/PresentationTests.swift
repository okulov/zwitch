import Testing
@testable import ZwitchCore

@Suite("Presentation - which actions to show")
struct PresentationTests {
    @Test("settings keeps the switch for normal states and offers recovery for blockers")
    func headerControl() {
        for h in [EngineHealth.active, .disabled, .secureInput] {
            #expect(Presentation.settingsControl(for: h) == .switching)
        }
        #expect(Presentation.settingsControl(for: .needsLayouts) == .inputSources)
        #expect(Presentation.settingsControl(for: .globeNotFree) == .globe)
        #expect(Presentation.settingsControl(for: .noAccessibility) == .accessibility)
        #expect(Presentation.settingsControl(for: .noInputMonitoring) == .accessibility)
        #expect(Presentation.settingsControl(for: .tapDisabled) == .retry)
    }


    @Test("active: no onboarding actions")
    func activeShowsNothing() {
        let a = Presentation.actions(health: .active, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a == UIActions())
        #expect(Presentation.isProblem(.active) == false)
    }

    @Test("disabled (turned off by the user): no onboarding actions - NOT an error")
    func disabledShowsNothing() {
        let a = Presentation.actions(health: .disabled, hasInputMonitoring: false, hasAccessibility: false)
        #expect(a == UIActions())
        #expect(Presentation.isProblem(.disabled) == false)
    }

    @Test("noAccessibility → AX request + check")
    func noAccessibility() {
        let a = Presentation.actions(health: .noAccessibility, hasInputMonitoring: false, hasAccessibility: false)
        #expect(a.requestAccessibility == true)
    }

    @Test("needsLayouts → layouts hint + check")
    func needsLayouts() {
        let a = Presentation.actions(health: .needsLayouts, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a.needsLayoutsHint == true)
    }

    @Test("secureInput → transient, not a problem, no actions")
    func secureInputIsTransient() {
        #expect(Presentation.isProblem(.secureInput) == false)
        let a = Presentation.actions(health: .secureInput, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a == UIActions())
    }

    @Test("globeNotFree → only free Globe, no check-and-enable")
    func globeNotFree() {
        let a = Presentation.actions(health: .globeNotFree, hasInputMonitoring: true, hasAccessibility: true)
        #expect(a.freeGlobe == true)
    }

    private func hidden(_ h: EngineHealth, pending: Bool = false) -> Bool {
        Presentation.isMenuBarIconVisible(showIcon: false, health: h, updatePending: pending)
    }

    @Test("hidden icon: calm states do not show it")
    func hiddenIconCalmStatesStayHidden() {
        #expect(!hidden(.active)); #expect(!hidden(.disabled)); #expect(!hidden(.secureInput))
    }

    @Test("hidden icon: a problem shows it")
    func hiddenIconProblemsShow() {
        for h in [EngineHealth.noAccessibility, .needsLayouts, .globeNotFree, .tapDisabled, .noInputMonitoring] {
            #expect(hidden(h), "\(h) must show the icon")
        }
    }

    @Test("hidden icon: a found update shows it in any engine state, including Secure Input")
    func hiddenIconUpdateShows() {
        for h in EngineHealth.allCases {
            #expect(hidden(h, pending: true), "\(h) with a pending update must show the icon")
        }
    }

    @Test("an enabled icon is always visible")
    func shownIconAlwaysVisible() {
        for h in EngineHealth.allCases { for p in [false, true] {
            #expect(Presentation.isMenuBarIconVisible(showIcon: true, health: h, updatePending: p))
        } }
    }
}

import Testing
@testable import ZwitchCore

@Suite("Strings")
struct StringsTests {
    @Test("the settings header draws a dot separately and uses the same wording as the menu")
    func settingsStatus() {
        for s in [Strings(.en), Strings(.ru)] {
            for health in EngineHealth.allCases {
                let marker = health == .active ? "🟢" : (health == .disabled ? "⚪️" : "🟠")
                for trigger in TriggerKind.allCases {
                    let text = s.statusText(health, trigger: trigger)
                    #expect(s.statusLine(health, trigger: trigger) == "\(marker) \(text)")
                    #expect(text.first?.isLetter == true)
                }
            }
        }
        #expect(Strings(.ru).statusText(.needsLayouts, trigger: .fn) == "Нужно ≥2 раскладок (Fn)")
        #expect(Strings(.ru).configure == "Настроить…")
        #expect(Strings(.en).configure == "Set Up…")
    }


    @Test("menu and settings show the selected trigger together with the localized status")
    func statusWithTrigger() {
        let ru = Strings(.ru)
        let en = Strings(.en)
        #expect(ru.statusLine(.active, trigger: .fn) == "🟢 Активно (Fn)")
        #expect(ru.statusLine(.disabled, trigger: .rightCommand) == "⚪️ Выключено (Right ⌘)")
        #expect(en.statusLine(.active, trigger: .capsLock) == "🟢 Active (Caps Lock)")
        #expect(en.statusLine(.globeNotFree, trigger: .fn) == "🟠 Globe key occupied (Fn)")
    }

    @Test("update found: the new and installed versions are in their places in the string, EN")
    func updateReadyEN() {
        #expect(Strings(.en).updateReady("0.2.0", installed: "0.1.9") == "Version 0.2.0 is available (you have 0.1.9)")
    }

    @Test("update found: the new and installed versions are in their places in the string, RU")
    func updateReadyRU() {
        #expect(Strings(.ru).updateReady("0.2.0", installed: "0.1.9") == "Доступна версия 0.2.0, установлена 0.1.9")
    }

    @Test("install button: EN and RU")
    func installButton() {
        #expect(Strings(.en).installUpdateEllipsis == "Install…")
        #expect(Strings(.ru).installUpdateEllipsis == "Установить…")
    }
}

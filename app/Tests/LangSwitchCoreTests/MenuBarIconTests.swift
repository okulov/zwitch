import Testing
import AppKit
@testable import LangSwitchCore

@Suite("MenuBarIcon — все символы валидны")
struct MenuBarIconTests {

    @Test("каждый health-кейс мапится на существующий SF Symbol")
    func everyHealthMapsToValidSymbol() {
        for health in EngineHealth.allCases {
            let name = MenuBarIcon.symbolName(for: health)
            let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            #expect(img != nil, "SF Symbol '\(name)' для \(health) не существует — иконка будет невидимой")
        }
    }
}

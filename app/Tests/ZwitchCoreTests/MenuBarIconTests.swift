import Testing
import AppKit
@testable import ZwitchCore

@Suite("MenuBarIcon — все символы валидны")
struct MenuBarIconTests {

    @Test("каждый health-кейс мапится на существующий SF Symbol")
    func everyHealthMapsToValidSymbol() {
        for health in EngineHealth.allCases {
            for pending in [false, true] {
                let name = MenuBarIcon.symbolName(for: health, updatePending: pending)
                let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)
                #expect(img != nil, "SF Symbol '\(name)' для \(health), updatePending=\(pending) не существует — иконка будет невидимой")
            }
        }
    }

    @Test("обновление без проблемы → клавиатура с бейджем")
    func updateBadge() {
        #expect(MenuBarIcon.symbolName(for: .active, updatePending: true) == "keyboard.badge.ellipsis")
        #expect(MenuBarIcon.symbolName(for: .disabled, updatePending: true) == "keyboard.badge.ellipsis")
    }

    @Test("проблема и Secure Input важнее обновления: треугольник, а не бейдж")
    func problemBeatsUpdate() {
        for h in EngineHealth.allCases where h != .active && h != .disabled {
            #expect(MenuBarIcon.symbolName(for: h, updatePending: true) == "exclamationmark.triangle.fill",
                    "\(h) с ожидающим обновлением должен показать треугольник")
        }
        #expect(MenuBarIcon.symbolName(for: .secureInput, updatePending: true) == "exclamationmark.triangle.fill")
    }
}

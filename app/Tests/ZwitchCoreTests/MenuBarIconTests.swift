import Testing
import AppKit
@testable import ZwitchCore

@Suite("MenuBarIcon - all symbols are valid")
struct MenuBarIconTests {

    @Test("every health case maps to an existing SF Symbol")
    func everyHealthMapsToValidSymbol() {
        for health in EngineHealth.allCases {
            for pending in [false, true] {
                let name = MenuBarIcon.symbolName(for: health, updatePending: pending)
                let img = NSImage(systemSymbolName: name, accessibilityDescription: nil)
                #expect(img != nil, "SF Symbol '\(name)' for \(health), updatePending=\(pending) does not exist - the icon would be invisible")
            }
        }
    }

    @Test("update without a problem → keyboard with a badge")
    func updateBadge() {
        #expect(MenuBarIcon.symbolName(for: .active, updatePending: true) == "keyboard.badge.ellipsis")
        #expect(MenuBarIcon.symbolName(for: .disabled, updatePending: true) == "keyboard.badge.ellipsis")
    }

    @Test("a problem and Secure Input outrank an update: triangle, not badge")
    func problemBeatsUpdate() {
        for h in EngineHealth.allCases where h != .active && h != .disabled {
            #expect(MenuBarIcon.symbolName(for: h, updatePending: true) == "exclamationmark.triangle.fill",
                    "\(h) with a pending update must show the triangle")
        }
        #expect(MenuBarIcon.symbolName(for: .secureInput, updatePending: true) == "exclamationmark.triangle.fill")
    }
}

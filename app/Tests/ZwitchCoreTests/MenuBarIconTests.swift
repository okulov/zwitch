import Testing
import AppKit
@testable import ZwitchCore

@Suite("MenuBarIcon - status symbols and layout indicator")
struct MenuBarIconTests {
    @Test("only manual disablement dims the menu bar icon; warnings stay legible")
    func disabledIconOpacity() {
        for health in EngineHealth.allCases {
            let opacity = MenuBarIcon.opacity(for: health)
            if health == .disabled {
                #expect(opacity > 0 && opacity <= 0.6)
            } else {
                #expect(opacity == 1)
            }
        }
    }

    @Test("input source selection distinguishes matching language codes and localized names")
    func distinctSourceIDs() {
        let first = LayoutIndicator(sourceID: "custom.a", language: "en", asciiCapable: true, localizedName: "English")
        let second = LayoutIndicator(sourceID: "custom.b", language: "en", asciiCapable: true, localizedName: "English")
        #expect(first.text == second.text)
        #expect(first.name == second.name)
        #expect(first.id == "custom.a")
        #expect(first != second)
    }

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

    @Test("a layout keeps the warning or update visible without replacing the letters")
    func layoutBadge() {
        #expect(MenuBarIcon.badge(for: .active, updatePending: false) == nil)
        #expect(MenuBarIcon.badge(for: .disabled, updatePending: false) == nil)
        #expect(MenuBarIcon.badge(for: .active, updatePending: true) == .update)
        #expect(MenuBarIcon.badge(for: .disabled, updatePending: true) == .update)
        #expect(MenuBarIcon.badge(for: .noAccessibility, updatePending: false) == .warning)
        #expect(MenuBarIcon.badge(for: .secureInput, updatePending: true) == .warning)
    }

    @Test("ABC and Russian PC have distinct shapes and the PC variant has a marker")
    func layoutLabels() {
        let abc = LayoutIndicator(sourceID: "com.apple.keylayout.ABC", language: "en", asciiCapable: true)
        #expect(abc.text == "A")
        #expect(!abc.filled)
        let pc = LayoutIndicator(sourceID: "com.apple.keylayout.RussianWin", language: "ru", asciiCapable: false)
        #expect(pc.text == "РУ▾")
        #expect(pc.filled)
        let ru = LayoutIndicator(sourceID: "com.apple.keylayout.Russian", language: "ru-RU", asciiCapable: false)
        #expect(ru.text == "РУ")
    }

    @Test("other sources use a compact language code, even with a script or region")
    func otherLayouts() {
        #expect(LayoutIndicator(sourceID: "custom.fr", language: "fr_CA", asciiCapable: true).text == "FR")
        #expect(LayoutIndicator(sourceID: "custom.zh", language: "zh-Hant", asciiCapable: false).text == "ZH")
        #expect(LayoutIndicator(sourceID: "custom.fil", language: "fil", asciiCapable: true).text == "FIL")
        #expect(LayoutIndicator(sourceID: "custom.Unknown", language: nil, asciiCapable: false).text == "UN")
        #expect(LayoutIndicator(sourceID: "", language: "", asciiCapable: false).text == "?")
    }

    @Test("four layouts wrap around and follow an external change in the middle of the cycle")
    func multipleLanguages() throws {
        let sources = ["com.apple.keylayout.ABC", "com.apple.keylayout.RussianWin",
                       "com.apple.keylayout.German", "com.apple.keylayout.Spanish-ISO"]
        let languages = ["en", "ru", "de", "es"]
        let cycle = LayoutCycler(sources: sources)
        var current = sources[0]
        for expected in ["РУ▾", "DE", "ES", "A"] {
            current = try #require(cycle.next(after: current))
            let index = try #require(sources.firstIndex(of: current))
            let indicator = LayoutIndicator(sourceID: current, language: languages[index], asciiCapable: index != 1)
            #expect(indicator.text == expected)
        }
        #expect(cycle.next(after: "com.apple.keylayout.German") == "com.apple.keylayout.Spanish-ISO")
    }

    @Test("the menu distinguishes layouts that share a language code")
    func layoutNames() {
        let us = LayoutIndicator(sourceID: "com.apple.keylayout.US", language: "en",
                                 asciiCapable: true, localizedName: "U.S.")
        let british = LayoutIndicator(sourceID: "com.apple.keylayout.British", language: "en",
                                      asciiCapable: true, localizedName: "British")
        #expect(us.text == british.text)
        #expect(us.name == "U.S.")
        #expect(british.name == "British")
        #expect(us != british)
    }
}

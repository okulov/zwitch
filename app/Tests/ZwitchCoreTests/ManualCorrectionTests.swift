import Foundation
import Testing
@testable import ZwitchCore

@Suite("Manual layout correction")
struct ManualCorrectionTests {
    @Test("Only the Discord native composer needs keyboard word selection")
    func discordSelection() {
        let discord = "com.hnc.Discord"
        #expect(CorrectionEditor.native.replacement(
            canSetSelectedText: false, canSetValue: true, canSetRange: true,
            bundleID: discord, role: "AXTextArea") == .unicodeWithWordSelection)
        #expect(CorrectionEditor.native.replacement(
            canSetSelectedText: false, canSetValue: false, canSetRange: true,
            bundleID: discord, role: "AXTextArea") == nil)
        #expect(CorrectionEditor.native.replacement(
            canSetSelectedText: true, canSetValue: true, canSetRange: true,
            bundleID: discord, role: "AXTextArea") == .selectedText)
        #expect(CorrectionEditor.web.replacement(
            canSetSelectedText: false, canSetValue: true, canSetRange: true,
            bundleID: discord, role: "AXTextArea") == .unicode)
        #expect(CorrectionEditor.native.replacement(
            canSetSelectedText: false, canSetValue: true, canSetRange: true,
            bundleID: discord, role: "AXTextField") == .unicode)
    }

    @Test("A composer with writable text and range can receive a verified Unicode replacement")
    func writableComposer() {
        for editor in [CorrectionEditor.native, .web] {
            #expect(editor.replacement(canSetSelectedText: false, canSetValue: true, canSetRange: true) == .unicode)
            #expect(editor.replacement(canSetSelectedText: false, canSetValue: false, canSetRange: true) == nil)
            #expect(editor.replacement(canSetSelectedText: false, canSetValue: true, canSetRange: false) == nil)
            #expect(editor.replacement(canSetSelectedText: false, canSetValue: false, canSetRange: false) == nil)
        }
    }

    @Test("Directly writable controls preserve the native and web editing paths")
    func writableSelection() {
        #expect(CorrectionEditor.native.replacement(
            canSetSelectedText: true, canSetValue: false, canSetRange: false) == .selectedText)
        #expect(CorrectionEditor.web.replacement(
            canSetSelectedText: true, canSetValue: false, canSetRange: false) == .unicode)
    }

    @Test("A web composer can be dozens of groups away from its web area")
    func nestedEditor() {
        let roles = ["AXTextArea"] + Array(repeating: "AXGroup", count: 23) + ["AXWebArea", "AXWindow"]
        let kind = CorrectionEditor.identify(from: 0, parent: { $0 + 1 }, role: { roles[$0] })
        #expect(kind == .web)
    }

    @Test("Window boundaries, missing roles and parent cycles never cause web input")
    func editorBoundaries() {
        let roles = ["AXTextArea", "AXGroup", "AXWindow", "AXWebArea"]
        let native = CorrectionEditor.identify(from: 0, parent: { $0 + 1 }, role: { roles[$0] })
        #expect(native == .native)
        let loop = CorrectionEditor.identify(from: 0, parent: { 1 - $0 }, role: { _ in "AXGroup" })
        #expect(loop == nil)
        let missing = CorrectionEditor.identify(from: 0, parent: { $0 + 1 }, role: { _ in nil })
        #expect(missing == nil)
    }

    @Test("Upgrading does not opt users in and a changed preference persists")
    func optIn() throws {
        var upgraded = try JSONDecoder().decode(ZwitchConfig.self, from: Data(#"{"trigger":"rightCommand"}"#.utf8))
        #expect(!upgraded.correctWithDoubleShift)
        #expect(!ZwitchConfig().correctWithDoubleShift)
        upgraded.correctWithDoubleShift = true
        let saved = try JSONEncoder().encode(upgraded)
        let restored = try JSONDecoder().decode(ZwitchConfig.self, from: saved)
        #expect(restored.correctWithDoubleShift)
        #expect(restored.trigger == .rightCommand)
    }

    private func fires(_ taps: [(DoubleShift.Event, UInt64)]) -> [UInt64] {
        var gesture = DoubleShift()
        return taps.compactMap { gesture.handle($0.0, at: $0.1) ? $0.1 : nil }
    }

    @Test("Two clean taps fire once on the second release, on either side")
    func doubleTap() {
        for side in [DoubleShift.Side.left, .right] {
            let events: [(DoubleShift.Event, UInt64)] = [
                (.down(side), 0), (.up(side), 55), (.down(side), 169), (.up(side), 230),
                (.down(side), 300), (.up(side), 350)
            ]
            #expect(fires(events) == [230])
        }
    }

    @Test("Typing, modifiers, overlap, missing edges, holds and slow taps cannot trigger a correction")
    func rejectsChords() {
        let up: DoubleShift.Event = .up(.left)
        let down: DoubleShift.Event = .down(.left)
        let tap = [(down, UInt64(0)), (up, UInt64(45))]
        let next = [(down, UInt64(120)), (up, UInt64(180))]
        #expect(fires([(down, 0), (.interrupted, 30), (up, 45)] + next).isEmpty)
        #expect(fires(tap + [(.interrupted, 60)] + next).isEmpty)
        #expect(fires(tap + [(down, 100), (.interrupted, 122), (up, 143)]).isEmpty)
        #expect(fires([(down, 0), (.down(.right), 10), (up, 30), (.up(.right), 40)] + next).isEmpty)
        #expect(fires(tap + [(.down(.right), 100), (.up(.right), 140)]).isEmpty)
        #expect(fires([(up, 40)] + next).isEmpty)
        #expect(fires(tap + [(down, 90), (up, 410)]).isEmpty)
        #expect(fires(tap + [(down, 800), (up, 840)]).isEmpty)
    }

    @Test("Word ranges count UTF-16 units, preserve trailing spaces, and stay on this line")
    func word() {
        #expect(CorrectionText.word(before: "👋 ghbdtn  ", offset: 0) == NSRange(location: 3, length: 6))
        #expect(CorrectionText.word(before: "old Привет", offset: 100) == NSRange(location: 104, length: 6))
        #expect(CorrectionText.word(before: "ghbdtn\n  ", offset: 0) == nil)
        #expect(CorrectionText.word(before: "cutOff", offset: 10) == nil)
        #expect(CorrectionText.word(before: "   ", offset: 0) == nil)
        #expect(CorrectionText.word(before: "ghbdtn", offset: 0) == NSRange(location: 0, length: 6))
    }

    @Test("A selection is converted by physical position with case, punctuation and emoji intact")
    func selection() throws {
        let pair = LayoutPair(current: "en", other: "ru", first: Array("Gghbdtn?v,"),
                              second: Array("Ппривет,мб"))
        let edit = try #require(pair.convert("Ghbdtn? v 👋\nghbdtn"))
        #expect(edit.text == "Привет, м 👋\nпривет")
        #expect(edit.target == "ru")
        let reversed = try #require(pair.convert(edit.text))
        #expect(reversed.text == "Ghbdtn? v 👋\nghbdtn")
        #expect(reversed.target == "en")
        #expect(pair.convert(" 123 👋") == nil)
    }

    @Test("Use a recent enabled layout, otherwise the next layout, never an input method")
    func multiple() {
        #expect(LayoutCycler(sources: ["abc", "fr", "ru"]).partner(for: "abc", previous: "ru") == "ru")
        #expect(LayoutCycler(sources: ["abc", "fr", "ru"]).partner(for: "abc", previous: "old") == "fr")
        #expect(LayoutCycler(sources: ["abc", "fr"]).partner(for: "ime", previous: "fr") == nil)
        #expect(LayoutCycler(sources: ["abc"]).partner(for: "abc", previous: nil) == nil)
    }
}

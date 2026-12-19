import Foundation
import Carbon.HIToolbox
import ZwitchCore

/// Layout switching via TISSelectInputSource with verification of the ACTUAL
/// result (we do not trust status). The target is chosen from the real current source
/// via LayoutCycler (not from an internal index).
public final class InputSourceSwitcher: @unchecked Sendable {
    public struct Result: Sendable, Equatable {
        public let requested: String?
        public let actual: String?
        public var ok: Bool { requested != nil && requested == actual }
    }

    public init() {}

    public static let selectedSourceChanged = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
    public static let enabledSourcesChanged = Notification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String)

    /// Read the selected source directly, including sources outside the switching cycle.
    @MainActor
    public static func currentLayoutIndicator() -> LayoutIndicator? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return indicator(for: source)
    }

    /// Include selectable input modes in the menu without changing the trigger's layout cycle.
    @MainActor
    public static func menuSources() -> [LayoutIndicator] {
        sources(layoutsOnly: false).compactMap { indicator(for: $0.ref) }
    }

    @MainActor
    public static func selectMenuSource(id: String) -> Bool {
        // Resolve again in case the user edited the list while the menu was open.
        guard let source = sources(layoutsOnly: false).first(where: { $0.id == id }) else { return false }
        TISSelectInputSource(source.ref)
        return currentSourceID() == id
    }

    @MainActor
    static func indicator(for source: TISInputSource) -> LayoutIndicator? {
        guard let id = sourceID(of: source) else { return nil }
        let language = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages).flatMap {
            Unmanaged<NSArray>.fromOpaque($0).takeUnretainedValue().firstObject as? String
        }
        let ascii = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsASCIICapable).map {
            CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque($0).takeUnretainedValue())
        }
        return LayoutIndicator(sourceID: id, language: language, asciiCapable: ascii ?? false,
                               localizedName: localizedName(of: source))
    }

    /// All enabled select-capable keyboard sources (layout-based).
    public static func enabledSelectableSourceIDs() -> [String] {
        sources().map(\.id)
    }

    /// (id, human-readable name) - for the UI without technical codes.
    public static func enabledSelectableSources() -> [(id: String, name: String)] {
        sources().map { ($0.id, localizedName(of: $0.ref) ?? shortName($0.id)) }
    }

    /// Localized name for a specific InputSourceID (for the menu/status).
    public static func displayName(for id: String) -> String {
        if let ref = sourceRef(forID: id), let name = localizedName(of: ref) { return name }
        return shortName(id)
    }

    private static func localizedName(of src: TISInputSource) -> String? {
        guard let ptr = TISGetInputSourceProperty(src, kTISPropertyLocalizedName) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    private static func shortName(_ id: String) -> String {
        id.split(separator: ".").last.map(String.init) ?? id
    }

    /// Switch to the next layout in the cycle. The pure selection logic is in LayoutCycler;
    /// only the TIS call and verification are here.
    @discardableResult
    public func switchNext() -> Result {
        // ONE layout list request per switch (TISCreateInputSourceList is not cheap - matters
        // for latency). The target ref is taken from the same list, not built again.
        let srcs = Self.sources()
        let current = Self.currentSourceID()
        let cycler = LayoutCycler(sources: srcs.map(\.id))
        guard let target = cycler.next(after: current) else {
            return Result(requested: nil, actual: current)
        }
        if let ref = srcs.first(where: { $0.id == target })?.ref {
            TISSelectInputSource(ref)
        }
        let actual = Self.currentSourceID()   // trust the actual result, not status
        return Result(requested: target, actual: actual)
    }

    // MARK: - TIS helpers

    private struct Source { let id: String; let ref: TISInputSource }

    private static func sources(layoutsOnly: Bool = true) -> [Source] {
        var props: [CFString: Any] = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable: true,
            kTISPropertyInputSourceIsEnabled: true,
        ]
        if layoutsOnly { props[kTISPropertyInputSourceType] = kTISTypeKeyboardLayout }
        guard let list = TISCreateInputSourceList(props as CFDictionary, false)?
            .takeRetainedValue() as? [TISInputSource] else { return [] }
        return list.compactMap { src in
            guard let id = sourceID(of: src) else { return nil }
            return Source(id: id, ref: src)
        }
    }

    private static func sourceRef(forID id: String) -> TISInputSource? {
        sources().first { $0.id == id }?.ref
    }

    private static func sourceID(of source: TISInputSource) -> String? {
        guard let ptr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }

    public static func currentSourceID() -> String? {
        guard let cur = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return nil }
        return sourceID(of: cur)
    }

    /// Resolve both layouts only on an explicit gesture. TIS references stay on main.
    @MainActor
    public static func correctionPair(previous: String?) -> LayoutPair? {
        let enabled = sources()
        guard let id = currentSourceID(),
              let other = LayoutCycler(sources: enabled.map(\.id)).partner(for: id, previous: previous),
              let first = enabled.first(where: { $0.id == id }),
              let second = enabled.first(where: { $0.id == other }),
              let a = keyTable(first.ref), let b = keyTable(second.ref) else { return nil }
        return LayoutPair(current: id, other: other, first: a, second: b)
    }

    @MainActor
    private static func keyTable(_ source: TISInputSource) -> [Character?]? {
        guard let ptr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(ptr).takeUnretainedValue()
        guard let bytes = CFDataGetBytePtr(data) else { return nil }
        let layout = UnsafeRawPointer(bytes).assumingMemoryBound(to: UCKeyboardLayout.self)
        let keyboard = UInt32(LMGetKbdType())
        var table = [Character?]()
        for modifiers in [UInt32(0), UInt32(shiftKey >> 8)] {
            for key: UInt16 in 0...50 {
                var dead: UInt32 = 0
                var count = 0
                var unit: UniChar = 0
                let status = UCKeyTranslate(layout, key, UInt16(kUCKeyActionDown), modifiers, keyboard,
                                            0, &dead, 1, &count, &unit)
                if status == noErr, dead == 0, count == 1, unit > 32, let scalar = Unicode.Scalar(unit) {
                    table.append(Character(scalar))
                } else {
                    table.append(nil)
                }
            }
        }
        return table
    }
}

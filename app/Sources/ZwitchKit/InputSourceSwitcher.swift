import Foundation
import Carbon.HIToolbox
import ZwitchCore

/// Layout switching via TISSelectInputSource with verification of the ACTUAL
/// result (we do not trust status). The target is chosen from the real current source
/// via LayoutCycler (not from an internal index - per Codex review).
public final class InputSourceSwitcher: @unchecked Sendable {
    public struct Result: Sendable, Equatable {
        public let requested: String?
        public let actual: String?
        public var ok: Bool { requested != nil && requested == actual }
    }

    public init() {}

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

    private static func sources() -> [Source] {
        // Only keyboard LAYOUTS, not IMEs/input modes (CJK) - otherwise the cycle
        // would include input modes and currentSourceID() might not match requested.
        let props: [CFString: Any] = [
            kTISPropertyInputSourceType: kTISTypeKeyboardLayout as Any,
            kTISPropertyInputSourceIsSelectCapable: true,
            kTISPropertyInputSourceIsEnabled: true,
        ]
        guard let list = TISCreateInputSourceList(props as CFDictionary, false)?
            .takeRetainedValue() as? [TISInputSource] else { return [] }
        return list.compactMap { src in
            guard let ptr = TISGetInputSourceProperty(src, kTISPropertyInputSourceID) else { return nil }
            let id = Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
            return Source(id: id, ref: src)
        }
    }

    private static func sourceRef(forID id: String) -> TISInputSource? {
        sources().first { $0.id == id }?.ref
    }

    static func currentSourceID() -> String? {
        guard let cur = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let ptr = TISGetInputSourceProperty(cur, kTISPropertyInputSourceID) else { return nil }
        return Unmanaged<CFString>.fromOpaque(ptr).takeUnretainedValue() as String
    }
}

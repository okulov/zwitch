import Foundation
import Carbon.HIToolbox
import LangSwitchCore

/// Переключение раскладки через TISSelectInputSource с проверкой ФАКТИЧЕСКОГО
/// результата (не доверяем status). Цель выбирается от реального current source
/// через LayoutCycler (а не от внутреннего индекса — по ревью Codex).
public final class InputSourceSwitcher: @unchecked Sendable {
    public struct Result: Sendable, Equatable {
        public let requested: String?
        public let actual: String?
        public var ok: Bool { requested != nil && requested == actual }
    }

    public init() {}

    /// Все enabled select-capable клавиатурные источники (layout-based).
    public static func enabledSelectableSourceIDs() -> [String] {
        sources().map(\.id)
    }

    /// (id, человекочитаемое имя) — для UI без технических кодов.
    public static func enabledSelectableSources() -> [(id: String, name: String)] {
        sources().map { ($0.id, localizedName(of: $0.ref) ?? shortName($0.id)) }
    }

    /// Локализованное имя для конкретного InputSourceID (для меню/статуса).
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

    /// Переключить на следующую раскладку в цикле. Чистая логика выбора — в LayoutCycler;
    /// здесь только TIS-вызов и верификация.
    @discardableResult
    public func switchNext() -> Result {
        // цикл по ЖИВОМУ списку включённых в системе раскладок — без фиксации в конфиге
        let cycler = LayoutCycler(sources: Self.enabledSelectableSourceIDs())
        let current = Self.currentSourceID()
        guard let target = cycler.next(after: current) else {
            return Result(requested: nil, actual: current)
        }
        if let ref = Self.sourceRef(forID: target) {
            TISSelectInputSource(ref)
        }
        let actual = Self.currentSourceID()   // доверяем фактическому, не status
        return Result(requested: target, actual: actual)
    }

    // MARK: - TIS helpers

    private struct Source { let id: String; let ref: TISInputSource }

    private static func sources() -> [Source] {
        // Только keyboard LAYOUT (раскладки), не IME/режимы ввода (CJK) — иначе цикл
        // включал бы input-modes, а currentSourceID() мог бы не совпасть с requested.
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

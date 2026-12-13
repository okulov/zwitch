import Foundation
import IOKit
import IOKit.hid
import ZwitchCore

/// Назначение Caps Lock → F18 через `IOHIDEventSystemClient` (`UserKeyMapping`) —
/// тот же механизм, что у `hidutil property --set`, root не нужен.
///
/// Зачем: `flagsChanged` Caps Lock отражает смену состояния замка, а не нажатие, поэтому
/// переключение шло вразнобой. F18 приходит как чистые keyDown/keyUp (см. `CapsTrigger`).
///
/// Вызывается только с main thread. Чужие пары в `UserKeyMapping` не трогаем:
/// добавляем/снимаем только `CapsLockRemap.pair` (слияние — в Core под тестами).
public final class KeyRemapper: @unchecked Sendable {
    private static let propertyKey = "UserKeyMapping"
    private static let srcKey = "HIDKeyboardModifierMappingSrc"
    private static let dstKey = "HIDKeyboardModifierMappingDst"

    private let client: IOHIDEventSystemClient

    public init() {
        client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    }

    /// Текущие пары `UserKeyMapping`; `nil`/пустой массив → `[]`.
    public func currentMappings() -> [KeyMappingPair] {
        guard let raw = IOHIDEventSystemClientCopyProperty(client, Self.propertyKey as CFString),
              let array = raw as? [[String: Any]] else { return [] }
        return array.compactMap { dict in
            guard let src = (dict[Self.srcKey] as? NSNumber)?.uint64Value,
                  let dst = (dict[Self.dstKey] as? NSNumber)?.uint64Value else { return nil }
            return KeyMappingPair(src: src, dst: dst)
        }
    }

    /// Включает Caps Lock → F18, сохраняя чужие пары.
    @discardableResult
    public func applyCapsLockRemap() -> Bool {
        let ok = write(CapsLockRemap.adding(to: currentMappings()))
        if !ok { NSLog("Zwitch[remap] apply failed") }
        return ok
    }

    /// Снимает нашу пару. Если её нет — ничего не пишем.
    @discardableResult
    public func removeCapsLockRemap() -> Bool {
        let current = currentMappings()
        guard current.contains(CapsLockRemap.pair) else { return true }
        let ok = write(CapsLockRemap.removing(from: current))
        if !ok { NSLog("Zwitch[remap] remove failed") }
        return ok
    }

    private func write(_ pairs: [KeyMappingPair]) -> Bool {
        let array: [[String: Any]] = pairs.map {
            [Self.srcKey: NSNumber(value: Int64(bitPattern: $0.src)),
             Self.dstKey: NSNumber(value: Int64(bitPattern: $0.dst))]
        }
        return IOHIDEventSystemClientSetProperty(client, Self.propertyKey as CFString, array as CFArray)
    }
}

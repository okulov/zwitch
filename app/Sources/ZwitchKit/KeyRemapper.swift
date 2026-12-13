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
    /// Серия неудач apply: лог один раз, пока не будет успеха (тик зовёт apply каждые 3 с).
    private var applyFailing = false

    public init() {
        client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    }

    /// Текущие пары `UserKeyMapping`. Свойство не задано → `[]`; прочитать не смогли → `nil`
    /// (fail closed: список, который не поняли, не перезаписываем).
    public func currentMappings() -> [KeyMappingPair]? {
        guard let raw = IOHIDEventSystemClientCopyProperty(client, Self.propertyKey as CFString) else { return [] }
        guard let array = raw as? [[String: Any]] else { return nil }
        var result: [KeyMappingPair] = []
        for dict in array {
            guard let src = (dict[Self.srcKey] as? NSNumber)?.uint64Value,
                  let dst = (dict[Self.dstKey] as? NSNumber)?.uint64Value else { return nil }
            result.append(KeyMappingPair(src: src, dst: dst))
        }
        return result
    }

    /// Включает Caps Lock → F18, сохраняя чужие пары; запоминает, что пара наша.
    @discardableResult
    public func applyCapsLockRemap() -> Bool {
        let ok = applyOnce()
        if ok { applyFailing = false }
        return ok
    }

    private func logApplyFailure(_ message: String) {
        guard !applyFailing else { return }
        applyFailing = true
        NSLog("%@", message)
    }

    private func applyOnce() -> Bool {
        guard let existing = currentMappings() else {
            logApplyFailure("Zwitch[remap] apply skipped: UserKeyMapping unreadable")
            return false
        }
        guard let boot = Self.bootSession() else {
            logApplyFailure("Zwitch[remap] apply skipped: boot session unreadable")
            return false
        }
        if let o = loadOwnership(), o.bootSession == boot, existing.contains(CapsLockRemap.pair) { return true }
        // Чужая идентичная пара уже делает нужное — владение не записываем, снимать её не будем.
        guard let plan = CapsLockRemap.planApply(existing: existing, bootSession: boot) else { return true }
        // Владение — ДО записи: крэш между ними оставит запись без пары, это безвредно.
        saveOwnership(plan.ownership)
        guard write(plan.mappings) else {
            saveOwnership(nil)
            logApplyFailure("Zwitch[remap] apply failed")
            return false
        }
        clearCapsLockState()
        return true
    }

    /// Снимает нашу пару (только если она наша). Нет владения — ничего не пишем.
    @discardableResult
    public func removeCapsLockRemap() -> Bool {
        guard let existing = currentMappings() else {
            NSLog("Zwitch[remap] remove skipped: UserKeyMapping unreadable")
            return false
        }
        guard let boot = Self.bootSession() else {
            NSLog("Zwitch[remap] remove skipped: boot session unreadable")
            return false
        }
        guard let mappings = CapsLockRemap.planRemove(existing: existing, ownership: loadOwnership(),
                                                      bootSession: boot) else {
            saveOwnership(nil)
            return true
        }
        guard write(mappings) else {
            NSLog("Zwitch[remap] remove failed")
            return false
        }
        saveOwnership(nil)
        return true
    }

    // MARK: - владение

    private static let ownershipKey = "CapsLockRemap.ownership.v2"

    private func loadOwnership() -> RemapOwnership? {
        guard let data = UserDefaults.standard.data(forKey: Self.ownershipKey) else { return nil }
        return try? JSONDecoder().decode(RemapOwnership.self, from: data)
    }

    private func saveOwnership(_ ownership: RemapOwnership?) {
        if let ownership, let data = try? JSONEncoder().encode(ownership) {
            UserDefaults.standard.set(data, forKey: Self.ownershipKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.ownershipKey)
        }
    }

    /// Идентификатор текущей загрузки (`kern.bootsessionuuid`). В отличие от `kern.boottime`
    /// не сдвигается при подводке часов. Не прочитали → `nil` (fail closed).
    private static func bootSession() -> String? {
        var size = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// Сбрасывает замок Caps Lock: пока клавиша шлёт F18, выключить его нечем,
    /// и горящий Caps остался бы горящим. Ошибки только в лог.
    private func clearCapsLockState() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(kIOHIDSystemClass))
        guard service != 0 else { NSLog("Zwitch[remap] caps state: no HID system service"); return }
        defer { IOObjectRelease(service) }
        var connect: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, UInt32(kIOHIDParamConnectType), &connect) == KERN_SUCCESS else {
            NSLog("Zwitch[remap] caps state: IOServiceOpen failed"); return
        }
        defer { IOServiceClose(connect) }
        if IOHIDSetModifierLockState(connect, Int32(kIOHIDCapsLockState), false) != KERN_SUCCESS {
            NSLog("Zwitch[remap] caps state: set failed")
        }
    }

    private func write(_ pairs: [KeyMappingPair]) -> Bool {
        let array: [[String: Any]] = pairs.map {
            [Self.srcKey: NSNumber(value: Int64(bitPattern: $0.src)),
             Self.dstKey: NSNumber(value: Int64(bitPattern: $0.dst))]
        }
        return IOHIDEventSystemClientSetProperty(client, Self.propertyKey as CFString, array as CFArray)
    }
}

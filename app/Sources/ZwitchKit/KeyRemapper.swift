import Foundation
import IOKit
import IOKit.hid
import ZwitchCore

/// Caps Lock → F18 remap via `IOHIDEventSystemClient` (`UserKeyMapping`) -
/// the same mechanism as `hidutil property --set`, no root needed.
///
/// Why: the Caps Lock `flagsChanged` reflects the lock state change, not a key press, so
/// switching was erratic. F18 arrives as clean keyDown/keyUp (see `CapsTrigger`).
///
/// Called from the main thread only. Foreign pairs in `UserKeyMapping` are left alone:
/// we only add/remove `CapsLockRemap.pair` (merging is in Core under tests).
public final class KeyRemapper: @unchecked Sendable {
    private static let propertyKey = "UserKeyMapping"
    private static let srcKey = "HIDKeyboardModifierMappingSrc"
    private static let dstKey = "HIDKeyboardModifierMappingDst"

    private let client: IOHIDEventSystemClient
    /// A series of apply failures: log once until a success (the tick calls apply every 3 s).
    private var applyFailing = false

    public init() {
        client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    }

    /// Current `UserKeyMapping` pairs. Property not set → `[]`; could not read → `nil`
    /// (fail closed: a list we did not understand is not overwritten).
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

    /// Enables Caps Lock → F18 while keeping foreign pairs; remembers that the pair is ours.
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
        // A foreign identical pair already does the job - we do not record ownership and will not remove it.
        guard let plan = CapsLockRemap.planApply(existing: existing, bootSession: boot) else { return true }
        // Ownership goes BEFORE the write: a crash between them leaves a record without a pair, which is harmless.
        saveOwnership(plan.ownership)
        guard write(plan.mappings) else {
            saveOwnership(nil)
            logApplyFailure("Zwitch[remap] apply failed")
            return false
        }
        clearCapsLockState()
        return true
    }

    /// Removes our pair (only if it is ours). No ownership - we write nothing.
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

    // MARK: - ownership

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

    /// Identifier of the current boot (`kern.bootsessionuuid`). Unlike `kern.boottime`
    /// it does not shift when the clock is adjusted. Could not read → `nil` (fail closed).
    private static func bootSession() -> String? {
        var size = 0
        guard sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0) == 0, size > 1 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.bootsessionuuid", &buffer, &size, nil, 0) == 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// Resets the Caps Lock lock state: while the key sends F18 there is no way to turn it off,
    /// and a lit Caps would stay lit. Errors go to the log only.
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

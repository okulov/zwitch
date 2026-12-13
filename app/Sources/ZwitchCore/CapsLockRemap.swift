/// Pure logic for the HID remap of Caps Lock → F18 (`UserKeyMapping`).
/// The system call lives in ZwitchKit; this file only merges pairs and decides when the remap is active.

/// One `UserKeyMapping` pair: HID usage of the source and of the destination.
public struct KeyMappingPair: Codable, Equatable, Sendable {
    public let src: UInt64
    public let dst: UInt64

    public init(src: UInt64, dst: UInt64) {
        self.src = src
        self.dst = dst
    }
}

/// Record that we installed our pair (persisted between launches).
public struct RemapOwnership: Codable, Equatable, Sendable {
    public var bootSession: String          // UUID of the boot (kern.bootsessionuuid): UserKeyMapping does not survive a reboot, so ownership only holds within one boot
    public var replaced: KeyMappingPair?    // a foreign pair with the same Src that we replaced; restored on removal

    public init(bootSession: String, replaced: KeyMappingPair?) {
        self.bootSession = bootSession
        self.replaced = replaced
    }
}

public enum CapsLockRemap {
    /// HID usage Caps Lock (page 0x07, usage 0x39).
    public static let capsLockUsage: UInt64 = 0x700000039
    /// HID usage F18 (page 0x07, usage 0x6D).
    public static let f18Usage: UInt64 = 0x70000006D

    /// Our pair: Caps Lock → F18.
    public static let pair = KeyMappingPair(src: capsLockUsage, dst: f18Usage)

    /// Adds our pair while keeping foreign ones. Pairs with the same Src are replaced by ours (idempotent).
    public static func adding(to existing: [KeyMappingPair]) -> [KeyMappingPair] {
        existing.filter { $0.src != capsLockUsage } + [pair]
    }

    /// Removes only our pair; everything else (including a foreign Caps Lock mapping) stays.
    public static func removing(from existing: [KeyMappingPair]) -> [KeyMappingPair] {
        existing.filter { $0 != pair }
    }

    /// What to write when enabling. `nil` means nothing to write: an identical pair is already in place (foreign, not ours).
    public static func planApply(existing: [KeyMappingPair], bootSession: String)
        -> (mappings: [KeyMappingPair], ownership: RemapOwnership)? {
        guard !existing.contains(pair) else { return nil }
        let replaced = existing.first { $0.src == capsLockUsage }
        return (adding(to: existing), RemapOwnership(bootSession: bootSession, replaced: replaced))
    }

    /// What to write when removing. `nil` means do not write: there is no ownership, it belongs to another boot, or our pair is gone.
    public static func planRemove(existing: [KeyMappingPair], ownership: RemapOwnership?, bootSession: String)
        -> [KeyMappingPair]? {
        guard let ownership, ownership.bootSession == bootSession, existing.contains(pair) else { return nil }
        var result = removing(from: existing)
        if let replaced = ownership.replaced, !result.contains(where: { $0.src == replaced.src }) {
            result.append(replaced)
        }
        return result
    }

    /// The remap is only needed while the engine runs with the Caps Lock trigger and Secure Input is off
    /// (under it the tap does not see F18 and the system does not see Caps Lock, so the key would be dead).
    public static func shouldBeActive(trigger: TriggerKind, engineRunning: Bool, secureInput: Bool) -> Bool {
        trigger == .capsLock && engineRunning && !secureInput
    }
}

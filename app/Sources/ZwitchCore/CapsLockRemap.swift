/// Чистая логика HID-переназначения Caps Lock → F18 (`UserKeyMapping`).
/// Системный вызов живёт в ZwitchKit, здесь — только слияние пар и условие активности.

/// Одна пара `UserKeyMapping`: HID usage источника и назначения.
public struct KeyMappingPair: Codable, Equatable, Sendable {
    public let src: UInt64
    public let dst: UInt64

    public init(src: UInt64, dst: UInt64) {
        self.src = src
        self.dst = dst
    }
}

/// Запись о том, что нашу пару поставили мы (хранится между запусками).
public struct RemapOwnership: Codable, Equatable, Sendable {
    public var bootSession: String          // UUID загрузки (kern.bootsessionuuid): UserKeyMapping не переживает перезагрузку → владение только в пределах загрузки
    public var replaced: KeyMappingPair?    // чужая пара с тем же Src, которую мы заменили; вернуть при снятии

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

    /// Наша пара: Caps Lock → F18.
    public static let pair = KeyMappingPair(src: capsLockUsage, dst: f18Usage)

    /// Добавляет нашу пару, сохраняя чужие. Пары с тем же Src заменяются нашей (идемпотентно).
    public static func adding(to existing: [KeyMappingPair]) -> [KeyMappingPair] {
        existing.filter { $0.src != capsLockUsage } + [pair]
    }

    /// Снимает только нашу пару; всё остальное (включая чужое назначение Caps Lock) остаётся.
    public static func removing(from existing: [KeyMappingPair]) -> [KeyMappingPair] {
        existing.filter { $0 != pair }
    }

    /// Что записать при включении. `nil` — писать нечего: такая же пара уже стоит (чужая, не наша).
    public static func planApply(existing: [KeyMappingPair], bootSession: String)
        -> (mappings: [KeyMappingPair], ownership: RemapOwnership)? {
        guard !existing.contains(pair) else { return nil }
        let replaced = existing.first { $0.src == capsLockUsage }
        return (adding(to: existing), RemapOwnership(bootSession: bootSession, replaced: replaced))
    }

    /// Что записать при снятии. `nil` — не писать: владения нет, оно от другой загрузки или нашей пары уже нет.
    public static func planRemove(existing: [KeyMappingPair], ownership: RemapOwnership?, bootSession: String)
        -> [KeyMappingPair]? {
        guard let ownership, ownership.bootSession == bootSession, existing.contains(pair) else { return nil }
        var result = removing(from: existing)
        if let replaced = ownership.replaced, !result.contains(where: { $0.src == replaced.src }) {
            result.append(replaced)
        }
        return result
    }

    /// Назначение нужно только пока движок запущен с триггером Caps Lock и нет Secure Input
    /// (под ним tap не видит F18, а система не видит Caps Lock — клавиша была бы мертва).
    public static func shouldBeActive(trigger: TriggerKind, engineRunning: Bool, secureInput: Bool) -> Bool {
        trigger == .capsLock && engineRunning && !secureInput
    }
}

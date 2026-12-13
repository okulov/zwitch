/// Чистая логика HID-переназначения Caps Lock → F18 (`UserKeyMapping`).
/// Системный вызов живёт в ZwitchKit, здесь — только слияние пар и условие активности.

/// Одна пара `UserKeyMapping`: HID usage источника и назначения.
public struct KeyMappingPair: Equatable, Sendable {
    public let src: UInt64
    public let dst: UInt64

    public init(src: UInt64, dst: UInt64) {
        self.src = src
        self.dst = dst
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

    /// Назначение нужно только пока движок реально запущен с триггером Caps Lock.
    public static func shouldBeActive(trigger: TriggerKind, engineRunning: Bool) -> Bool {
        trigger == .capsLock && engineRunning
    }
}

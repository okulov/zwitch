import Foundation
import LangSwitchCore

/// Detect / optional set / restore системного ключа `com.apple.HIToolbox` → `AppleFnUsageType`.
/// `0` = Do Nothing (Globe свободен для нашего триггера) — подтверждено эмпирически.
///
/// ВАЖНО (по ревью Codex): ключ недокументирован; запись НЕ гарантирует live-подхват
/// уже запущенным HIToolbox/WindowServer без релогина. Поэтому:
///  - не писать молча при старте;
///  - писать только по явному действию пользователя;
///  - после записи делать live-verify нажатием Globe (это уже на стороне онбординга);
///  - бэкап старого значения хранить, но restore «при удалении» не обещать
///    (drag-to-trash хука не даёт).
public struct GlobeKeyManager: Sendable {
    public static let domain = "com.apple.HIToolbox"
    static let key = "AppleFnUsageType"
    static let backupKey = "LangSwitch.AppleFnUsageType.backup"        // Int; -1 = ключ отсутствовал
    static let hasBackupKey = "LangSwitch.AppleFnUsageType.hasBackup"  // защита от перезаписи бэкапа

    public init() {}

    /// Текущее значение. nil — ключ не задан (трактуем как «неизвестно, не свободен»).
    public func current() -> GlobeFnUsage? {
        guard let v = CFPreferencesCopyValue(
            Self.key as CFString, Self.domain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost
        ) as? Int else { return nil }
        return GlobeFnUsage(rawValue: v)
    }

    public func isGlobeFree() -> Bool {
        current()?.isFreeForTrigger ?? false
    }

    /// Освободить Globe (AppleFnUsageType=0) с бэкапом старого значения.
    /// Возвращает false, если синхронизация не удалась. Live-подхват НЕ гарантирован —
    /// вызывающий должен сделать verify нажатием Globe.
    @discardableResult
    public func freeGlobe() -> Bool {
        let old = CFPreferencesCopyValue(
            Self.key as CFString, Self.domain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost
        ) as? Int
        // бэкап ОДНОКРАТНО — повторный free не должен затереть исходное значение нулём
        if !UserDefaults.standard.bool(forKey: Self.hasBackupKey) {
            UserDefaults.standard.set(old ?? -1, forKey: Self.backupKey)  // -1 = ключа не было
            UserDefaults.standard.set(true, forKey: Self.hasBackupKey)
        }
        CFPreferencesSetValue(
            Self.key as CFString, 0 as CFNumber, Self.domain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost
        )
        return CFPreferencesAppSynchronize(Self.domain as CFString)
    }

    /// Вернуть прежнее значение Globe. Если ключа изначально не было — удалить наш.
    @discardableResult
    public func restore() -> Bool {
        guard UserDefaults.standard.bool(forKey: Self.hasBackupKey),
              let backup = UserDefaults.standard.object(forKey: Self.backupKey) as? Int else { return false }
        let value: CFNumber? = backup >= 0 ? backup as CFNumber : nil   // nil → удалить ключ
        CFPreferencesSetValue(
            Self.key as CFString, value, Self.domain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost
        )
        UserDefaults.standard.removeObject(forKey: Self.hasBackupKey)
        UserDefaults.standard.removeObject(forKey: Self.backupKey)
        return CFPreferencesAppSynchronize(Self.domain as CFString)
    }
}

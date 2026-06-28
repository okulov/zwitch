import Foundation
import LangSwitchCore

/// Чтение системного ключа `com.apple.HIToolbox` → `AppleFnUsageType`.
/// `0` = Do Nothing (Globe свободен для нашего триггера) — подтверждено эмпирически.
///
/// ВАЖНО: программную ЗАПИСЬ этого ключа намеренно НЕ делаем. Её isGlobeFree() читал бы
/// обратно как «свободно», хотя WindowServer не подхватил значение live (нужен перезаход),
/// и Zwitch конфликтовал бы с нативным Globe (двойное переключение). Освобождение Globe
/// делается пользователем в System Settings (там значение применяется вживую).
public struct GlobeKeyManager: Sendable {
    static let domain = "com.apple.HIToolbox"
    static let key = "AppleFnUsageType"
    static let backupKey = "Zwitch.AppleFnUsageType.backup"   // Int; -1 = ключа не было
    static let hasBackupKey = "Zwitch.AppleFnUsageType.hasBackup"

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

    /// Освободить Globe: AppleFnUsageType=0 (Do Nothing). На большинстве машин подхватывается
    /// вживую. Старое значение бэкапим однократно (для restore при удалении).
    @discardableResult
    public func freeGlobe() -> Bool {
        if !UserDefaults.standard.bool(forKey: Self.hasBackupKey) {
            let old = CFPreferencesCopyValue(Self.key as CFString, Self.domain as CFString,
                                             kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? Int
            UserDefaults.standard.set(old ?? -1, forKey: Self.backupKey)
            UserDefaults.standard.set(true, forKey: Self.hasBackupKey)
        }
        CFPreferencesSetValue(Self.key as CFString, 0 as CFNumber, Self.domain as CFString,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        return CFPreferencesAppSynchronize(Self.domain as CFString)
    }

    /// Вернуть прежнее значение Globe (если был бэкап).
    @discardableResult
    public func restore() -> Bool {
        guard UserDefaults.standard.bool(forKey: Self.hasBackupKey),
              let backup = UserDefaults.standard.object(forKey: Self.backupKey) as? Int else { return false }
        let value: CFNumber? = backup >= 0 ? backup as CFNumber : nil   // nil → удалить ключ
        CFPreferencesSetValue(Self.key as CFString, value, Self.domain as CFString,
                              kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        UserDefaults.standard.removeObject(forKey: Self.hasBackupKey)
        UserDefaults.standard.removeObject(forKey: Self.backupKey)
        return CFPreferencesAppSynchronize(Self.domain as CFString)
    }
}

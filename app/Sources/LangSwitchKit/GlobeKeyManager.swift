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

    public init() {}

    /// Текущее значение. nil — ключ не задан (трактуем как «неизвестно, не свободен»).
    ///
    /// ВАЖНО: сначала синхронизируем домен. CFPreferences в долгоживущем процессе кэширует
    /// значения; без сброса кэша мы бы читали старое значение после того, как пользователь
    /// поменял Globe в System Settings (статус «Активно» не обновлялся бы).
    public func current() -> GlobeFnUsage? {
        CFPreferencesAppSynchronize(Self.domain as CFString)
        guard let v = CFPreferencesCopyValue(
            Self.key as CFString, Self.domain as CFString,
            kCFPreferencesCurrentUser, kCFPreferencesAnyHost
        ) as? Int else { return nil }
        return GlobeFnUsage(rawValue: v)
    }

    public func isGlobeFree() -> Bool {
        current()?.isFreeForTrigger ?? false
    }
}

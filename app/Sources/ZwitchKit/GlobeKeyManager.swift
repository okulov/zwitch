import Foundation
import ZwitchCore

/// Reads the system key `com.apple.HIToolbox` → `AppleFnUsageType`.
/// `0` = Do Nothing (Globe is free for our trigger) - confirmed empirically.
///
/// IMPORTANT: we deliberately do NOT write this key programmatically. isGlobeFree() would read
/// it back as "free" even though WindowServer did not pick the value up live (a re-login is needed),
/// and Zwitch would conflict with the native Globe (double switching). Freeing Globe
/// is done by the user in System Settings (the value applies live there).
public struct GlobeKeyManager: Sendable {
    static let domain = "com.apple.HIToolbox"
    static let key = "AppleFnUsageType"

    public init() {}

    /// Current value. nil - the key is not set (treated as "unknown, not free").
    ///
    /// IMPORTANT: synchronize the domain first. CFPreferences caches values in a long-lived
    /// process; without flushing the cache we would read the old value after the user
    /// changed Globe in System Settings (the "Active" status would not update).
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

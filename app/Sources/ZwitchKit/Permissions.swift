import Foundation
import CoreGraphics
import ApplicationServices
import Carbon.HIToolbox

/// Checking and REQUESTING TCC permissions.
///
/// IMPORTANT (Codex diagnosis): for CGEventTap the right API is CoreGraphics
/// CGPreflightListenEventAccess / CGRequestListenEventAccess, NOT IOHIDRequestAccess
/// (that one is for IOHIDManager/IOHIDDevice). It is CGRequestListenEventAccess that registers
/// the app in the Input Monitoring list and shows the system prompt.
public enum Permissions {
    public static var hasInputMonitoring: Bool { CGPreflightListenEventAccess() }
    public static var hasAccessibility: Bool { AXIsProcessTrusted() }

    /// Secure Input (password field etc.) - while active, the event tap receives no events,
    /// so switching will not work. Transient, clears by itself.
    public static var isSecureInputActive: Bool { IsSecureEventInputEnabled() }

    /// System Input Monitoring prompt + registration in the list. true if already/became granted.
    @discardableResult
    public static func requestInputMonitoring() -> Bool { CGRequestListenEventAccess() }

    /// System Accessibility prompt (asynchronous - the return value does not change immediately).
    public static func promptAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
}

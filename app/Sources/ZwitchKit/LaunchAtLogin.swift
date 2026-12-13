import Foundation
import ServiceManagement

/// Launch at login via SMAppService (macOS 13+). Works correctly only
/// for an app in /Applications (not from a build folder).
public enum LaunchAtLogin {
    public static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    @discardableResult
    public static func setEnabled(_ on: Bool) -> Bool {
        do {
            if on { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            return true
        } catch {
            NSLog("Zwitch[login] SMAppService \(on ? "register" : "unregister") failed: \(error)")
            return false
        }
    }
}

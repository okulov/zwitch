import Foundation
import ServiceManagement

/// Автозапуск при входе через SMAppService (macOS 13+). Работает корректно только
/// для приложения в /Applications (не из build-папки).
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

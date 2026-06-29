import Foundation
import CoreGraphics
import ApplicationServices
import Carbon.HIToolbox

/// Проверка и ЗАПРОС TCC-прав.
///
/// ВАЖНО (диагностика Codex): для CGEventTap правильный API — CoreGraphics
/// CGPreflightListenEventAccess / CGRequestListenEventAccess, а НЕ IOHIDRequestAccess
/// (тот для IOHIDManager/IOHIDDevice). Именно CGRequestListenEventAccess регистрирует
/// приложение в списке Input Monitoring и показывает системный prompt.
public enum Permissions {
    public static var hasInputMonitoring: Bool { CGPreflightListenEventAccess() }
    public static var hasAccessibility: Bool { AXIsProcessTrusted() }

    /// Secure Input (поле пароля и т.п.) — пока активен, event tap не получает события,
    /// переключение не сработает. Транзиентное, само снимается.
    public static var isSecureInputActive: Bool { IsSecureEventInputEnabled() }

    /// Системный prompt Input Monitoring + регистрация в списке. true, если уже/стало granted.
    @discardableResult
    public static func requestInputMonitoring() -> Bool { CGRequestListenEventAccess() }

    /// Системный prompt Accessibility (асинхронный — return value сразу не меняется).
    public static func promptAccessibility() {
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
}

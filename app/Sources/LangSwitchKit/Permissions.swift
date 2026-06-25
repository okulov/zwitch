import Foundation
import IOKit.hid
import ApplicationServices

/// Проверка и ЗАПРОС TCC-прав. Запрос делать по явному клику пользователя,
/// не молча при старте (ревью Codex).
public enum Permissions {
    public static var hasInputMonitoring: Bool {
        IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted
    }
    public static var hasAccessibility: Bool {
        AXIsProcessTrusted()
    }

    /// Системный диалог Input Monitoring. Возвращает true, если уже/стало granted.
    @discardableResult
    public static func requestInputMonitoring() -> Bool {
        IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
    }

    /// Системный диалог Accessibility (асинхронный — return value сразу не меняется).
    public static func promptAccessibility() {
        // Глобальная var kAXTrustedCheckOptionPrompt не concurrency-safe в Swift 6;
        // её значение — стабильная строка "AXTrustedCheckOptionPrompt".
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
}

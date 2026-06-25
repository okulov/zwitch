import SwiftUI
import LangSwitchCore

/// Zwitch — меню-бар приложение (LSUIElement). Пока: статус, enable/disable,
/// освобождение Globe, выход. Онбординг/настройки/live key-tester — следующий инкремент.
@main
struct ZwitchApp: App {
    @StateObject private var controller = AppController()

    var body: some Scene {
        MenuBarExtra("Zwitch", systemImage: menuIcon) {
            MenuContent(controller: controller)
        }
        .menuBarExtraStyle(.menu)
    }

    private var menuIcon: String {
        switch controller.effectiveHealth {
        case .active: return "keyboard.fill"
        default: return "keyboard.badge.exclamationmark"
        }
    }
}

struct MenuContent: View {
    @ObservedObject var controller: AppController

    var body: some View {
        Text(statusLine)
        if controller.effectiveHealth == .globeNotFree {
            Button("Освободить Globe (Fn)") { controller.freeGlobe() }
        }
        Divider()
        Text("Триггер: \(triggerName)")
        Text("Раскладки: \(controller.layouts.joined(separator: " ⇄ "))")
        Text("Последнее: \(controller.lastSwitch)")
        Divider()
        Button(controller.isRunning ? "Выключить" : "Включить") { controller.toggle() }
        Button("Обновить статус") { controller.refresh() }
        Divider()
        Button("Выйти") { NSApplication.shared.terminate(nil) }
    }

    private var statusLine: String {
        switch controller.effectiveHealth {
        case .active:             return "● Активно"
        case .noInputMonitoring:  return "○ Нужен Input Monitoring"
        case .noAccessibility:    return "○ Нужен Accessibility"
        case .tapDisabled:        return "○ Перехват отключён"
        case .globeNotFree:       return "○ Globe занят системой"
        case .secureInput:        return "○ Secure Input активен"
        }
    }

    private var triggerName: String {
        switch controller.trigger {
        case .fn: return "Fn"
        case .capsLock: return "Caps Lock"
        case .rightCommand: return "Right ⌘"
        }
    }
}

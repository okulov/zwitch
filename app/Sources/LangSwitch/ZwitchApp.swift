import SwiftUI
import LangSwitchCore

/// Zwitch — меню-бар приложение (LSUIElement). Первый рабочий онбординг:
/// статус, чеклист прав с кнопками запроса/настроек, освобождение Globe, ретрай.
@main
struct ZwitchApp: App {
    @StateObject private var controller = AppController()

    var body: some Scene {
        MenuBarExtra("Zwitch", systemImage: MenuBarIcon.symbolName(for: controller.health)) {
            MenuContent(controller: controller)
        }
        .menuBarExtraStyle(.menu)
    }
}

struct MenuContent: View {
    @ObservedObject var controller: AppController

    var body: some View {
        Text(statusLine)

        if controller.health != .active {
            Divider()
            if !controller.hasInputMonitoring {
                Button("① Запросить Input Monitoring") { controller.requestInputMonitoring() }
                Button("   Открыть настройки…") { controller.openPrivacyInputMonitoring() }
            }
            if !controller.hasAccessibility {
                Button("② Запросить Accessibility") { controller.requestAccessibility() }
                Button("   Открыть настройки…") { controller.openPrivacyAccessibility() }
            }
            if controller.health == .needsLayouts {
                Text("Включите ≥2 раскладок в системе")
                Button("   Открыть настройки клавиатуры…") { controller.openKeyboardSettings() }
            }
            if controller.health == .globeNotFree {
                Button("Освободить Globe (Fn → Do Nothing)") { controller.freeGlobe() }
            }
            Button("↻ Проверить и включить") { controller.checkAndEnable() }
        }

        Divider()
        Text("Триггер: \(triggerName)")
        Text("Раскладки: \(controller.layouts.isEmpty ? "—" : controller.layouts.joined(separator: " ⇄ "))")
        Text("Последнее: \(controller.lastSwitch)")

        Divider()
        Button(controller.isRunning ? "Выключить" : "Включить") { controller.toggle() }
        Button("Обновить статус") { controller.refresh() }
        Button("Выйти") { NSApplication.shared.terminate(nil) }
    }

    private var statusLine: String {
        switch controller.health {
        case .active:             return "● Активно"
        case .disabled:           return "○ Выключено"
        case .needsLayouts:       return "○ Нужно ≥2 раскладок"
        case .noInputMonitoring:  return "○ Нужен Input Monitoring"
        case .noAccessibility:    return "○ Нужен Accessibility"
        case .tapDisabled:        return "○ Перехват отключён системой"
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

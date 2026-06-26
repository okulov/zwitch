import SwiftUI
import AppKit
import LangSwitchCore

/// Zwitch — меню-бар приложение (LSUIElement). Онбординг + настройки
/// (выбор триггера и раскладок).
@main
struct ZwitchApp: App {
    @StateObject private var controller = AppController()

    var body: some Scene {
        MenuBarExtra("Zwitch", systemImage: MenuBarIcon.symbolName(for: controller.health)) {
            MenuContent(controller: controller)
        }
        .menuBarExtraStyle(.menu)

        Settings {
            SettingsView(controller: controller)
        }
    }
}

struct MenuContent: View {
    @ObservedObject var controller: AppController
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Text(statusLine)
            .onAppear { controller.refresh() }   // актуальный статус при открытии меню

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
        if !controller.missingLayouts.isEmpty {
            Text("⚠ Недоступны: \(controller.missingLayouts.joined(separator: ", "))")
        }
        Text("Последнее: \(controller.lastSwitch)")

        Divider()
        Button("Настройки…") { NSApp.activate(ignoringOtherApps: true); openSettings() }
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
        switch controller.triggerKind {
        case .fn: return "Fn"
        case .capsLock: return "Caps Lock"
        case .rightCommand: return "Right ⌘"
        }
    }
}

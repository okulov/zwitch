import SwiftUI
import AppKit
import LangSwitchCore

/// Zwitch — меню-бар приложение (LSUIElement).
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

    private var s: Strings { controller.strings }

    var body: some View {
        Text(statusLine)
            .onAppear { controller.refresh() }

        let a = controller.actions
        if controller.isProblem {
            Divider()
            if a.requestInputMonitoring {
                Button(s.requestInputMonitoring) { controller.requestInputMonitoring() }
                Button(s.openSettingsEllipsis) { controller.openPrivacyInputMonitoring() }
            }
            if a.requestAccessibility {
                Button(s.requestAccessibility) { controller.requestAccessibility() }
                Button(s.openSettingsEllipsis) { controller.openPrivacyAccessibility() }
            }
            if a.needsLayoutsHint {
                Text(s.needLayoutsHint)
                Button(s.openKeyboardSettings) { controller.openKeyboardSettings() }
            }
            if a.freeGlobe {
                if controller.globeApplied {
                    Text(s.globeApplied)
                } else {
                    Button(s.freeGlobe) { controller.freeGlobe() }
                }
            }
            if a.checkAndEnable {
                Button(s.checkAndEnable) { controller.checkAndEnable() }
            }
        }

        Divider()
        Text(s.triggerLabel(triggerName))
        Text(s.layoutsLabel(layoutsDisplay))
        if !controller.missingLayouts.isEmpty {
            Text(s.unavailableLabel(controller.missingLayouts.map(controller.displayName).joined(separator: ", ")))
        }
        Text(s.lastLabel(lastSwitchDisplay))

        Divider()
        Button(s.settingsEllipsis) { NSApp.activate(ignoringOtherApps: true); openSettings() }
        Button(controller.isRunning ? s.disable : s.enable) { controller.toggle() }
        Button(s.refreshStatus) { controller.refresh() }
        Button(s.quit) { NSApplication.shared.terminate(nil) }
    }

    private var statusLine: String {
        switch controller.health {
        case .active:             return s.statusActive
        case .disabled:           return s.statusDisabled
        case .needsLayouts:       return s.statusNeedsLayouts
        case .noInputMonitoring:  return s.statusNoInputMonitoring
        case .noAccessibility:    return s.statusNoAccessibility
        case .tapDisabled:        return s.statusTapDisabled
        case .globeNotFree:       return s.statusGlobeNotFree
        case .secureInput:        return s.statusSecureInput
        }
    }

    private var layoutsDisplay: String {
        controller.layouts.isEmpty ? "—" : controller.layouts.map(controller.displayName).joined(separator: " ⇄ ")
    }

    private var lastSwitchDisplay: String {
        controller.lastSwitch == "—" ? "—" : controller.displayName(String(controller.lastSwitch.split(separator: " ").first ?? "—"))
    }

    private var triggerName: String {
        switch controller.triggerKind {
        case .fn: return "Fn"
        case .capsLock: return "Caps Lock"
        case .rightCommand: return "Right ⌘"
        }
    }
}

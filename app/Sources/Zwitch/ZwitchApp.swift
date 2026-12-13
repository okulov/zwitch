import SwiftUI
import AppKit
import ZwitchCore

/// Zwitch - a menu bar app (LSUIElement).
@main
struct ZwitchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var controller = AppController.shared

    var body: some Scene {
        MenuBarExtra("Zwitch",
                     systemImage: MenuBarIcon.symbolName(for: controller.health,
                                                         updatePending: controller.updatePending != nil),
                     isInserted: Binding(
                        get: { controller.iconVisible },
                        // The system removes the icon only when the user dragged it out with ⌘-drag.
                        // We do not write true: visibility is controlled by the setting and iconVisible.
                        set: { if !$0 { controller.hideIconByUser() } })) {
            MenuContent(controller: controller)
        }
        .menuBarExtraStyle(.menu)
    }
}

struct MenuContent: View {
    @ObservedObject var controller: AppController

    private var s: Strings { controller.strings }

    var body: some View {
        Text(statusLine)
            .onAppear { controller.reconcile() }   // refresh immediately (background polling keeps it fresh anyway)

        if let v = controller.updatePending {
            Divider()
            Button(s.updateAvailable(v)) { controller.checkForUpdates() }
        }

        let a = controller.actions
        if controller.isProblem {
            Divider()
            if a.requestAccessibility {
                Button(s.requestAccessibility) { controller.requestAccessibility() }
                Button(s.openSettingsEllipsis) { controller.openPrivacyAccessibility() }
            }
            if a.needsLayoutsHint {
                Text(s.needLayoutsHint)
                Button(s.openKeyboardSettings) { controller.openKeyboardSettings() }
            }
            if a.freeGlobe {
                Button(s.freeGlobe) { controller.freeGlobe() }
            }
        }

        Divider()
        Text(s.triggerLabel(triggerName))

        Divider()
        Button(s.checkForUpdatesEllipsis) { controller.checkForUpdates() }
        Button(s.settingsEllipsis) { controller.showSettings() }
        Button(controller.isRunning ? s.disable : s.enable) { controller.toggle() }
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

    private var triggerName: String {
        switch controller.triggerKind {
        case .fn: return "Fn"
        case .capsLock: return "Caps Lock"
        case .rightCommand: return "Right ⌘"
        }
    }
}

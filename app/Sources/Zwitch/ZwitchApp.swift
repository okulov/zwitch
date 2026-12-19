import SwiftUI
import AppKit
import ZwitchCore

/// Zwitch - a menu bar app (LSUIElement).
@main
struct ZwitchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var controller = AppController.shared

    var body: some Scene {
        MenuBarExtra(isInserted: Binding(
            get: { controller.iconVisible },
            // Only remember removal by the user. A problem or update may force visibility.
            set: { if !$0 { controller.hideIconByUser() } })) {
            MenuContent(controller: controller)
        } label: {
            if controller.config.showsInputSourceName, let source = controller.currentInputSource {
                HStack(spacing: 4) {
                    statusIcon
                    Text(verbatim: source.name)
                }
            } else {
                statusIcon
            }
        }
        .menuBarExtraStyle(.menu)
    }

    @ViewBuilder private var statusIcon: some View {
        let pending = controller.updatePending != nil
        let opacity = MenuBarIcon.opacity(for: controller.health)
        if let layout = controller.layoutIndicator {
            let badge = MenuBarIcon.badge(for: controller.health, updatePending: pending)
            Image(nsImage: layout.image(badge: badge).menuBarTemplate(opacity: opacity))
                .accessibilityLabel("Zwitch, \(layout.name)")
        } else {
            let name = MenuBarIcon.symbolName(for: controller.health, updatePending: pending)
            if opacity < 1, let symbol = NSImage(systemSymbolName: name, accessibilityDescription: "Zwitch") {
                Image(nsImage: symbol.menuBarTemplate(opacity: opacity))
                    .accessibilityLabel("Zwitch")
            } else {
                Image(systemName: name).accessibilityLabel("Zwitch")
            }
        }
    }
}

struct MenuContent: View {
    @ObservedObject var controller: AppController

    private var s: Strings { controller.strings }

    var body: some View {
        if !controller.inputMenuSources.isEmpty {
            inputSourcePicker
            Divider()
        }
        if controller.config.showsInputMenuExtras {
            Toggle(s.showInputSourceName, isOn: $controller.config.showInputSourceName)
            Divider()
            Button(s.keyboardSettings) { controller.openInputSources() }
            Divider()
        }
        Text(s.statusLine(controller.health, trigger: controller.triggerKind))
            .onAppear { controller.reconcile() }   // refresh immediately (background polling keeps it fresh anyway)

        if let v = controller.updatePending {
            Divider()
            Button(s.updateAvailable(v)) { controller.checkForUpdates() }
        }

        if controller.isProblem {
            let a = controller.actions
            Divider()
            if a.requestAccessibility {
                Button(s.requestAccessibility) { controller.requestAccessibility() }
                Button(s.openSettingsEllipsis) { controller.openPrivacyAccessibility() }
            }
            if a.needsLayoutsHint {
                Text(s.needLayoutsHint)
                if !controller.config.showsInputMenuExtras {
                    Button(s.openKeyboardSettings) { controller.openKeyboardSettings() }
                }
            }
            if a.freeGlobe {
                Button(s.freeGlobe) { controller.freeGlobe() }
            }
        }

        Divider()
        Button(s.checkForUpdatesEllipsis) { controller.checkForUpdates() }
        Button(s.settingsEllipsis) { controller.showSettings() }
        Button(controller.isRunning ? s.disable : s.enable) { controller.toggle() }
        Button(s.quit) { NSApplication.shared.terminate(nil) }
    }

    private var inputSourcePicker: some View {
        ForEach(controller.inputMenuSources) { source in
            Toggle(isOn: Binding(
                get: { controller.currentInputSource?.id == source.id },
                set: { if $0 { controller.selectInputSource(source.id) } }
            )) {
                Label {
                    Text(verbatim: source.name)
                } icon: {
                    Image(nsImage: source.image(badge: nil, inMenu: true))
                }
            }
        }
    }
}

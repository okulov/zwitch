import SwiftUI
import AppKit
import ZwitchCore

/// A plain Escape closes Settings even when no SwiftUI control has keyboard focus.
final class SettingsWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.charactersIgnoringModifiers == "\u{1b}",
           event.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]) {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

struct SettingsView: View {
    @ObservedObject var controller: AppController
    let onClose: () -> Void

    private var s: Strings { controller.strings }
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                header
                Divider()
                triggerSection
                layoutsInfo
                Divider()
                preferencesSection
                Divider()
                updatesSection
                Divider()
                keyTesterSection
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()
            Button(s.done, action: onClose)
                .keyboardShortcut(.defaultAction)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
        }
        .frame(width: 460)                     // height follows the content (no empty bottom)
        .fixedSize(horizontal: false, vertical: true)
        .focusEffectDisabled()                 // remove the focus ring
        .onAppear { controller.reconcile() }
        .onDisappear {
            controller.stopKeyTest()
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 46, height: 46)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Zwitch").font(.title2).bold()
                    Text("v\(appVersion)").font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 7) {
                    Circle().fill(statusColor).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(s.statusText(controller.health, trigger: controller.triggerKind))
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            headerControl.fixedSize()
        }
    }

    private var statusColor: Color {
        switch controller.health {
        case .active: .green
        case .disabled: .secondary
        default: .orange
        }
    }

    @ViewBuilder private var headerControl: some View {
        switch Presentation.settingsControl(for: controller.health) {
        case .switching:
            Toggle(s.switching, isOn: Binding(
                get: { controller.isRunning },
                set: { if $0 != controller.isRunning { controller.toggle() } }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
        case .inputSources:
            Button(s.configure) { controller.openInputSources() }
        case .accessibility:
            Button(s.configure) { controller.openPrivacyAccessibility() }
        case .globe:
            Button(s.configure) { controller.freeGlobe() }
        case .retry:
            Button(s.retry) { controller.startEngine() }
        }
    }

    private var triggerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.triggerKey).font(.headline)
            Picker("", selection: $controller.config.trigger) {
                Text("Fn / 🌐").tag(TriggerKind.fn)
                Text("Caps Lock").tag(TriggerKind.capsLock)
                Text("Right ⌘").tag(TriggerKind.rightCommand)
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
        }
    }

    // layouts come from the system - shown read-only, without checkboxes
    private var layoutsInfo: some View {
        let names = controller.layouts.map(controller.displayName)
        return Text(s.layoutsLabel(names.isEmpty ? "—" : names.joined(separator: " ⇄ ")))
            .font(.callout)
            .foregroundColor(.secondary)
    }

    private var preferencesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(s.language).font(.headline)
                Picker("", selection: $controller.config.language) {
                    Text(s.langEnglish).tag(AppLanguage.en)
                    Text(s.langRussian).tag(AppLanguage.ru)
                    Text(s.langSystem).tag(AppLanguage.system)
                }
                .labelsHidden()
                .frame(width: 160)
            }
            Toggle(s.launchAtLogin, isOn: $controller.launchAtLoginEnabled)
            Toggle(s.doubleShift, isOn: $controller.config.correctWithDoubleShift)
                .help(s.doubleShiftHint)
            Toggle(s.showMenuBarIcon, isOn: $controller.config.showMenuBarIcon)
            if controller.config.showMenuBarIcon {
                Toggle(s.showCurrentLayout, isOn: $controller.config.showCurrentLayout)
                    .padding(.leading, 20)
                Toggle(s.showInputMenu, isOn: $controller.config.showInputMenu)
                    .padding(.leading, 20)
            } else {
                Text(s.showMenuBarIconHint).font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private var updatesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(s.updatesHeader).font(.headline)
            Toggle(s.checkAutomatically, isOn: $controller.autoCheckUpdates)
            if let pending = controller.updatePending {
                Text(s.updateReady(pending, installed: appVersion)).font(.caption).foregroundColor(.secondary)
            }
            Button(controller.updatePending == nil ? s.checkNow : s.installUpdateEllipsis) {
                controller.checkForUpdates()
            }
                .buttonStyle(.bordered)
                .controlSize(.small)
        }
    }

    private var keyTesterSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.keyTester).font(.headline)
            Text(s.keyTesterHint).font(.caption).foregroundColor(.secondary)
            HStack {
                Button(controller.isTesting ? s.keyTesterStop : s.keyTesterStart) {
                    controller.isTesting ? controller.stopKeyTest() : controller.startKeyTest()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                if controller.isTesting {
                    Text(controller.lastTestedKey.isEmpty ? s.keyTesterWaiting : controller.lastTestedKey)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

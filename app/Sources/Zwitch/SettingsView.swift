import SwiftUI
import AppKit
import ZwitchCore

struct SettingsView: View {
    @ObservedObject var controller: AppController
    let onClose: () -> Void

    // staged: applied on "Done", rolled back on "Cancel"
    @State private var trigger: TriggerKind = .fn
    @State private var lang: AppLanguage = .en
    @State private var launch: Bool = false
    @State private var showIcon: Bool = true
    @State private var showLayout: Bool = false
    @State private var autoUpdates: Bool = true

    private var s: Strings { controller.strings }
    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text(s.settingsTitle).font(.title2).bold()
                    Spacer()
                    Text("v\(appVersion)").font(.caption).foregroundColor(.secondary)
                }

                statusSection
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
            // footer with buttons - always visible
            HStack {
                Button(s.cancel) { onClose() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(s.done) {
                    controller.apply(trigger: trigger, language: lang, launchAtLogin: launch,
                                     showMenuBarIcon: showIcon, showCurrentLayout: showLayout,
                                     autoCheckUpdates: autoUpdates)
                    onClose()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 460)                     // height follows the content (no empty bottom)
        .fixedSize(horizontal: false, vertical: true)
        .focusEffectDisabled()                 // remove the focus ring
        .onAppear {
            controller.reconcile()
            trigger = controller.config.trigger
            lang = controller.config.language
            launch = controller.launchAtLoginEnabled
            showIcon = controller.config.showMenuBarIcon
            showLayout = controller.config.showCurrentLayout
            autoUpdates = controller.autoCheckUpdates
        }
        .onDisappear {
            controller.stopKeyTest()
        }
    }

    // MARK: - actions block (as in the menu)

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(s.status).font(.headline)
                Spacer()
                Text(statusLine)
            }
            HStack {
                Button(controller.isRunning ? s.disable : s.enable) { controller.toggle() }
                Button(s.refreshStatus) { controller.reconcile() }
            }
            if controller.actions.requestAccessibility {
                Button(s.requestAccessibility) { controller.requestAccessibility() }
                Button("Open settings…") { controller.openPrivacyAccessibility() }
            }
            if controller.actions.needsLayoutsHint {
                Text(s.needLayoutsHint).font(.caption).foregroundColor(.secondary)
            }
            if controller.actions.freeGlobe {
                Button(s.freeGlobe) { controller.freeGlobe() }
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private var triggerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.triggerKey).font(.headline)
            Picker("", selection: $trigger) {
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
                Picker("", selection: $lang) {
                    Text(s.langEnglish).tag(AppLanguage.en)
                    Text(s.langRussian).tag(AppLanguage.ru)
                    Text(s.langSystem).tag(AppLanguage.system)
                }
                .labelsHidden()
                .frame(width: 160)
            }
            Toggle(s.launchAtLogin, isOn: $launch)
            Toggle(s.showMenuBarIcon, isOn: $showIcon)
            if showIcon {
                Toggle(s.showCurrentLayout, isOn: $showLayout)
                    .padding(.leading, 20)
            } else {
                Text(s.showMenuBarIconHint).font(.caption).foregroundColor(.secondary)
            }
        }
    }

    private var updatesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(s.updatesHeader).font(.headline)
            Toggle(s.checkAutomatically, isOn: $autoUpdates)
            if let pending = controller.updatePending {
                Text(s.updateReady(pending, installed: appVersion)).font(.caption).foregroundColor(.secondary)
            }
            Button(controller.updatePending == nil ? s.checkNow : s.installUpdateEllipsis) {
                controller.checkForUpdates()   // immediately, not staged; when an update is found it brings up the Sparkle window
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
}

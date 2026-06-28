import SwiftUI
import AppKit
import LangSwitchCore

struct SettingsView: View {
    @ObservedObject var controller: AppController
    @Environment(\.dismiss) private var dismiss

    @State private var trigger: TriggerKind = .fn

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
                keyTesterSection
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()
            // футер с кнопками — всегда виден
            HStack {
                Button(s.cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(s.done) {
                    controller.reconfigure(trigger: trigger)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(width: 460)                     // высота — по контенту (без пустого низа)
        .fixedSize(horizontal: false, vertical: true)
        .focusEffectDisabled()                 // убрать focus ring
        .onAppear {
            NSApp.setActivationPolicy(.regular)  // показать в Dock/Cmd+Tab пока открыто
            NSApp.activate(ignoringOtherApps: true)
            controller.refresh()
            trigger = controller.config.trigger
        }
        .onDisappear {
            controller.stopKeyTest()
            NSApp.setActivationPolicy(.accessory)
        }
    }

    // MARK: - блок действий (как в меню)

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(s.status).font(.headline)
                Spacer()
                Text(statusLine)
            }
            HStack {
                Button(controller.isRunning ? s.disable : s.enable) { controller.toggle() }
                Button(s.refreshStatus) { controller.refresh() }
            }
            if controller.actions.requestInputMonitoring {
                Button(s.requestInputMonitoring) { controller.requestInputMonitoring() }
                Button("Open settings…") { controller.openPrivacyInputMonitoring() }
            }
            if controller.actions.requestAccessibility {
                Button(s.requestAccessibility) { controller.requestAccessibility() }
                Button("Open settings…") { controller.openPrivacyAccessibility() }
            }
            if controller.actions.needsLayoutsHint {
                Text(s.needLayoutsHint).font(.caption).foregroundColor(.secondary)
            }
            if controller.actions.freeGlobe {
                if controller.globeApplied {
                    Text(s.globeApplied).font(.caption).foregroundColor(.secondary)
                } else {
                    Button(s.freeGlobe) { controller.freeGlobe() }
                }
            }
            if controller.actions.checkAndEnable {
                Button(s.checkAndEnable) { controller.checkAndEnable() }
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

    // раскладки берутся из системы — показываем read-only, без галочек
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
                Picker("", selection: languageBinding) {
                    Text(s.langEnglish).tag(AppLanguage.en)
                    Text(s.langRussian).tag(AppLanguage.ru)
                    Text(s.langSystem).tag(AppLanguage.system)
                }
                .labelsHidden()
                .frame(width: 160)
            }
            Toggle(s.launchAtLogin, isOn: launchBinding)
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

    // MARK: - bindings

    private var languageBinding: Binding<AppLanguage> {
        Binding(get: { controller.config.language }, set: { controller.setLanguage($0) })
    }
    private var launchBinding: Binding<Bool> {
        Binding(get: { controller.launchAtLoginEnabled }, set: { controller.setLaunchAtLogin($0) })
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

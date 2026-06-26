import SwiftUI
import LangSwitchCore

struct SettingsView: View {
    @ObservedObject var controller: AppController
    @Environment(\.dismiss) private var dismiss

    @State private var trigger: TriggerKind = .fn
    @State private var selected: [String] = []

    private var s: Strings { controller.strings }
    private var sources: [(id: String, name: String)] { controller.enabledSourcesWithNames() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text(s.settingsTitle).font(.title2).bold()

                statusSection
                Divider()
                triggerSection
                layoutsSection
                Divider()
                preferencesSection
                Divider()
                keyTesterSection

                HStack {
                    Button(s.cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                    Spacer()
                    Button(s.done) {
                        controller.reconfigure(trigger: trigger, layoutIDs: selected)
                        dismiss()
                    }
                    .disabled(selected.count < 2)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
            .frame(width: 460)
        }
        .frame(maxHeight: 640)
        .onAppear {
            controller.refresh()
            trigger = controller.config.trigger
            selected = controller.config.layoutIDs.filter { id in sources.contains { $0.id == id } }
        }
        .onDisappear { controller.stopKeyTest() }   // не оставлять tap активным
    }

    // MARK: - блок действий (как в меню)

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(s.status).font(.headline)
                Spacer()
                Text(statusLine).foregroundColor(controller.health == .active ? .green : .orange)
            }
            HStack {
                Button(controller.isRunning ? s.disable : s.enable) { controller.toggle() }
                Button(s.refreshStatus) { controller.refresh() }
            }
            if controller.actions.requestInputMonitoring {
                Button(s.requestInputMonitoring) { controller.requestInputMonitoring() }
                Button(s.openSettingsEllipsis.trimmingCharacters(in: .whitespaces)) { controller.openPrivacyInputMonitoring() }
            }
            if controller.actions.requestAccessibility {
                Button(s.requestAccessibility) { controller.requestAccessibility() }
                Button(s.openSettingsEllipsis.trimmingCharacters(in: .whitespaces)) { controller.openPrivacyAccessibility() }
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

    private var layoutsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.layoutsHeader).font(.headline)
            ForEach(sources, id: \.id) { src in
                Toggle(src.name, isOn: binding(for: src.id))   // имя без кода
            }
            if selected.count < 2 {
                Text(s.selectAtLeastTwo).font(.caption).foregroundColor(.orange)
            }
        }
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
                if controller.isTesting {
                    Text(controller.lastTestedKey.isEmpty ? s.keyTesterWaiting : controller.lastTestedKey)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: - bindings / helpers

    private var languageBinding: Binding<AppLanguage> {
        Binding(get: { controller.config.language }, set: { controller.setLanguage($0) })
    }
    private var launchBinding: Binding<Bool> {
        Binding(get: { controller.launchAtLoginEnabled }, set: { controller.setLaunchAtLogin($0) })
    }

    private func binding(for id: String) -> Binding<Bool> {
        Binding(
            get: { selected.contains(id) },
            set: { on in
                if on { if !selected.contains(id) { selected.append(id) } }
                else { selected.removeAll { $0 == id } }
            }
        )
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

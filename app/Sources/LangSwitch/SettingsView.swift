import SwiftUI
import LangSwitchCore

struct SettingsView: View {
    @ObservedObject var controller: AppController
    @Environment(\.dismiss) private var dismiss

    @State private var trigger: TriggerKind = .fn
    @State private var selected: [String] = []      // выбранные в порядке цикла

    private var enabled: [String] { controller.enabledSourceIDs() }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Настройки Zwitch").font(.title2).bold()

            VStack(alignment: .leading, spacing: 6) {
                Text("Клавиша-триггер").font(.headline)
                Picker("", selection: $trigger) {
                    Text("Fn / 🌐").tag(TriggerKind.fn)
                    Text("Caps Lock").tag(TriggerKind.capsLock)
                    Text("Right ⌘").tag(TriggerKind.rightCommand)
                }
                .pickerStyle(.radioGroup)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Раскладки в цикле (≥2, порядок переключения)").font(.headline)
                ForEach(enabled, id: \.self) { id in
                    Toggle(isOn: binding(for: id)) {
                        Text(shortName(id)) + Text("  \(id)").font(.caption).foregroundColor(.secondary)
                    }
                }
                if selected.count < 2 {
                    Text("Выбери минимум 2 раскладки").font(.caption).foregroundColor(.orange)
                }
            }

            HStack {
                Button("Отмена") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Готово") {
                    controller.reconfigure(trigger: trigger, layoutIDs: selected)
                    dismiss()
                }
                .disabled(selected.count < 2)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
        .onAppear {
            trigger = controller.config.trigger
            selected = controller.config.layoutIDs.filter(enabled.contains)
        }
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

    private func shortName(_ id: String) -> String {
        id.split(separator: ".").last.map(String.init) ?? id
    }
}

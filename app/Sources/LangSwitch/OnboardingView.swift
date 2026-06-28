import SwiftUI
import LangSwitchCore

/// Первый запуск / незавершённая настройка: проводим через Accessibility и освобождение Globe.
/// Обновляется live (таймер дёргает reconcile), пока пользователь выставляет настройки.
struct OnboardingView: View {
    @ObservedObject var controller: AppController
    let onClose: () -> Void

    private var s: Strings { controller.strings }
    private let tick = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    private var needsGlobe: Bool { controller.triggerKind == .fn && !controller.globeFree }
    private var needsLayouts: Bool { controller.layouts.count < 2 }
    private var allGood: Bool { controller.hasAccessibility && !needsGlobe && !needsLayouts }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(s.onboardingTitle).font(.title2).bold()

            step(done: controller.hasAccessibility,
                 title: s.stepAccessibility, hint: s.stepAccessibilityHint,
                 button: controller.hasAccessibility ? nil : s.grant) {
                controller.requestAccessibility()
            }

            if controller.triggerKind == .fn {
                step(done: !needsGlobe,
                     title: s.stepGlobe, hint: s.stepGlobeHint,
                     button: needsGlobe ? s.openSettingsBtn : nil) {
                    controller.freeGlobe()
                }
            }

            if needsLayouts {
                step(done: false, title: s.statusNeedsLayouts, hint: s.stepLayoutsHint,
                     button: s.openSettingsBtn) { controller.openKeyboardSettings() }
            }

            Divider()
            HStack {
                if allGood { Text(s.allSet).foregroundColor(.green) }
                Spacer()
                Button(allGood ? s.done2 : s.onboardingClose) { onClose() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(28)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .focusEffectDisabled()
        .onReceive(tick) { _ in controller.reconcile() }   // подхватываем изменения из System Settings
        .onAppear { controller.reconcile() }
    }

    @ViewBuilder
    private func step(done: Bool, title: String, hint: String, button: String?, action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(done ? "✓" : "○")
                .font(.system(.title3, design: .monospaced))
                .foregroundColor(done ? .green : .orange)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(hint).font(.callout).foregroundColor(.secondary)
                if let button {
                    Button(button, action: action)
                        .buttonStyle(.bordered).controlSize(.small)
                        .padding(.top, 2)
                }
            }
            Spacer()
        }
    }
}

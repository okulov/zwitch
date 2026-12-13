import AppKit
import Sparkle

/// Обёртка над Sparkle 2 с «мягкими напоминаниями» (gentle reminders): плановая проверка
/// НЕ открывает окно (у меню-бар-приложения оно вырвало бы фокус), а только сообщает
/// версию через `onPendingChange` — AppController ставит бейдж на иконку. Окно Sparkle
/// показывается лишь по явному действию пользователя («Проверить обновления»).
@MainActor
final class UpdaterService: NSObject, SPUStandardUserDriverDelegate {
    private let onPendingChange: @MainActor (String?) -> Void
    private var controller: SPUStandardUpdaterController!

    init(onPendingChange: @escaping @MainActor (String?) -> Void) {
        self.onPendingChange = onPendingChange
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true,
                                                  updaterDelegate: nil,
                                                  userDriverDelegate: self)
    }

    /// Автопроверка раз в сутки (SUScheduledCheckInterval). Пишет в UserDefaults Sparkle.
    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    /// Ручная проверка. LSUIElement-приложение без .regular не выводит окно на фронт;
    /// назад в .accessory вернёт onPendingChange(nil) в конце сессии (AppController).
    func checkForUpdates() {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    // MARK: - SPUStandardUserDriverDelegate

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Плановую проверку окном не показываем: только бейдж (см. willHandleShowingUpdate).
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { false }

    /// handleShowingUpdate == false → окно не показано, значит отмечаем «обновление ждёт».
    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate else { return }
        let version = update.displayVersionString
        MainActor.assumeIsolated { onPendingChange(version) }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated { onPendingChange(nil) }
    }
}

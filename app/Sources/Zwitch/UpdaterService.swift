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
    /// Sparkle сейчас ведёт сессию с окнами (проверка, окно обновления, загрузка, алерт).
    /// Пока true, AppController не возвращает .accessory: иначе окно Sparkle пропало бы из
    /// Dock/Cmd+Tab и могло уйти под другие приложения. Не @Published: вьюхи его не читают.
    private(set) var isShowingUI = false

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
    /// canCheckForUpdates == false - идёт фоновая проверка или апдейтер не стартовал: Sparkle
    /// только пишет в лог и выходит (SPUUpdater.m, checkForUpdates), окна не будет, Dock не трогаем.
    /// При ожидающем мягком напоминании оно true (SPUUpdater.m, updateShownHandler), так что
    /// пункт «Доступно обновление» открывает окно.
    func checkForUpdates() {
        guard controller.updater.canCheckForUpdates else { return }
        isShowingUI = true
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
    /// true → Sparkle сам показывает окно обновления (ручная проверка нашла версию).
    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        guard !handleShowingUpdate else {
            MainActor.assumeIsolated { isShowingUI = true }
            return
        }
        let version = update.displayVersionString
        MainActor.assumeIsolated { onPendingChange(version) }
    }

    /// Конец любой показанной сессии: установка, «Пропустить», «Напомнить позже», отмена,
    /// «обновлений нет» и ошибка после OK - всё идёт через dismissUpdateInstallation.
    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated {
            isShowingUI = false   // до onPendingChange: он решает, убирать ли Dock-иконку
            onPendingChange(nil)
        }
    }
}

import AppKit
import Sparkle

/// Wrapper over Sparkle 2 with "gentle reminders": a scheduled check
/// does NOT open a window (it would steal focus from a menu bar app) and only reports
/// the version via `onPendingChange` - AppController puts a badge on the icon. The Sparkle window
/// is shown only on an explicit user action ("Check for Updates").
@MainActor
final class UpdaterService: NSObject, SPUStandardUserDriverDelegate {
    private let onPendingChange: @MainActor (String?) -> Void
    private var updater: SPUUpdater!
    /// Sparkle is currently running a session with windows (check, update window, download).
    /// While true, AppController does not return to .accessory: otherwise the Sparkle window would vanish from
    /// Dock/Cmd+Tab and could end up behind other apps. Not @Published: views do not read it.
    private(set) var isShowingUI = false

    init(onPendingChange: @escaping @MainActor (String?) -> Void,
         onResult: @escaping @MainActor (NSError, NSAlert.Style) -> Void) {
        self.onPendingChange = onPendingChange
        super.init()
        let driver = UpdateUserDriver(delegate: self, onResult: onResult)
        updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: nil)
        do {
            try updater.start()
        } catch {
            // Let the app finish launching before reporting an invalid updater configuration.
            DispatchQueue.main.async { onResult(error as NSError, .warning) }
        }
    }

    /// Auto-check once a day (SUScheduledCheckInterval). Writes to Sparkle's UserDefaults.
    var automaticallyChecks: Bool {
        get { updater.automaticallyChecksForUpdates }
        set { updater.automaticallyChecksForUpdates = newValue }
    }

    /// Manual check. An LSUIElement app without .regular does not bring a window to the front;
    /// onPendingChange(nil) at the end of the session returns it to .accessory (AppController).
    /// canCheckForUpdates == false - a background check is running or the updater did not start: Sparkle
    /// only logs and exits (SPUUpdater.m, checkForUpdates), there will be no window, we leave the Dock alone.
    /// With a pending gentle reminder it is true (SPUUpdater.m, updateShownHandler), so
    /// the "Update available" item opens the window.
    func checkForUpdates() {
        guard updater.canCheckForUpdates else { return }
        isShowingUI = true
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        updater.checkForUpdates()
    }

    // MARK: - SPUStandardUserDriverDelegate

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    /// We do not show a window for a scheduled check: only the badge (see willHandleShowingUpdate).
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { false }

    /// handleShowingUpdate == false → the window was not shown, so we mark "update pending".
    /// true → Sparkle shows the update window itself (a manual check found a version).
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

    /// End of any shown session: install, "Skip", "Remind Me Later", cancel,
    /// "no updates" and errors all go through dismissUpdateInstallation.
    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated {
            isShowingUI = false   // before onPendingChange: it decides whether to remove the Dock icon
            onPendingChange(nil)
        }
    }
}

/// Sparkle normally runs these two alerts modally, disabling every MenuBarExtra action.
/// Hand the result to the app and let Sparkle close its progress UI immediately.
/// Update offers, downloads and installation keep the standard driver behavior.
@MainActor
private final class UpdateUserDriver: SPUStandardUserDriver {
    private let onResult: @MainActor (NSError, NSAlert.Style) -> Void

    init(delegate: SPUStandardUserDriverDelegate, onResult: @escaping @MainActor (NSError, NSAlert.Style) -> Void) {
        self.onResult = onResult
        super.init(hostBundle: .main, delegate: delegate)
    }

    override func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        onResult(error as NSError, .informational)
        acknowledgement()
    }

    override func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        onResult(error as NSError, .warning)
        acknowledgement()
    }
}

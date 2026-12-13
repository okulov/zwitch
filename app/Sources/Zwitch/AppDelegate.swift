import AppKit

/// Делегат приложения: снимает Caps Lock-назначение при выходе, в том числе по SIGTERM/SIGINT/SIGHUP.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var signalSources: [DispatchSourceSignal] = []

    override init() {
        super.init()
        // kill, «Завершить» в Мониторе активности, Ctrl-C, закрытие терминала → штатный terminate,
        // иначе процесс умрёт с активным назначением и Caps Lock останется мёртвым.
        // В init, а не в applicationDidFinishLaunching: обработчики должны стоять до старта движка.
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { NSApplication.shared.terminate(nil) } }
            source.resume()
            signalSources.append(source)
        }
    }

    /// Повторный запуск приложения (иконка скрыта, Finder/Spotlight) открывает настройки.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated { AppController.shared.showSettings() }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppController.shared.stopEngine() }
    }
}

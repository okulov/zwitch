import AppKit

/// Делегат приложения: снимает Caps Lock-назначение при выходе, в том числе по SIGTERM.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var sigtermSource: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // SIGTERM (kill, «Завершить» в Мониторе активности) → штатный terminate,
        // иначе процесс умрёт с активным назначением и Caps Lock останется мёртвым.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { NSApp.terminate(nil) }
        source.resume()
        sigtermSource = source
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppController.shared.stopEngine() }
    }
}

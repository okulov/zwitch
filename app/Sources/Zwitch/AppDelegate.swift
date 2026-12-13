import AppKit

/// App delegate: removes the Caps Lock remap on exit, including on SIGTERM/SIGINT/SIGHUP.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var signalSources: [DispatchSourceSignal] = []

    override init() {
        super.init()
        // kill, "Quit" in Activity Monitor, Ctrl-C, closing the terminal → normal terminate,
        // otherwise the process would die with the remap active and Caps Lock would stay dead.
        // In init, not in applicationDidFinishLaunching: handlers must be in place before the engine starts.
        for sig in [SIGTERM, SIGINT, SIGHUP] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { NSApplication.shared.terminate(nil) } }
            source.resume()
            signalSources.append(source)
        }
    }

    /// A repeated app launch (icon hidden, Finder/Spotlight) opens settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainActor.assumeIsolated { AppController.shared.showSettings() }
        return false
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppController.shared.stopEngine() }
    }
}

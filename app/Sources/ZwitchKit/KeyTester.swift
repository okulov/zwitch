import Foundation
import CoreGraphics
import ApplicationServices

/// Live key tester: a temporary LISTEN-ONLY tap (does not suppress events) - shows
/// whether macOS sees the pressed key. For diagnosing external keyboards (is their Fn visible).
/// Does not conflict with the main engine: listen-only, swallows nothing.
public final class KeyTester: @unchecked Sendable {
    public struct Hit: Sendable {
        public let keyCode: Int64
        public let isFlagsChanged: Bool
        public let fnFlag: Bool
        public let rawFlags: UInt64
    }

    private let onHit: @Sendable (Hit) -> Void
    private var tap: CFMachPort?
    private var thread: Thread?
    private var tapRunLoop: CFRunLoop?
    private var runLoopSource: CFRunLoopSource?
    private var started = false

    public init(onHit: @escaping @Sendable (Hit) -> Void) { self.onHit = onHit }

    public var canRun: Bool { AXIsProcessTrusted() }

    @discardableResult
    public func start() -> Bool {
        guard !started, AXIsProcessTrusted() else { return false }

        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            let tester = Unmanaged<KeyTester>.fromOpaque(userInfo!).takeUnretainedValue()
            tester.report(type: type, event: event)
            return Unmanaged.passUnretained(event)   // listen-only: we suppress nothing
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        self.tap = tap

        // Readiness semaphore (as in EventTapEngine): the thread sets tapRunLoop/runLoopSource
        // before start() returns, otherwise stop() would read them as nil and skip CFRunLoopStop.
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            guard let self, let tap = self.tap else { ready.signal(); return }
            let rl = CFRunLoopGetCurrent()
            self.tapRunLoop = rl
            let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            self.runLoopSource = src
            CFRunLoopAddSource(rl, src, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            ready.signal()
            CFRunLoopRun()
        }
        thread.name = "zwitch.keytester"
        self.thread = thread
        started = true
        thread.start()
        _ = ready.wait(timeout: .now() + 1.0)
        return true
    }

    public func stop() {
        guard started else { return }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let rl = tapRunLoop {
            if let src = runLoopSource { CFRunLoopRemoveSource(rl, src, .commonModes) }
            CFRunLoopStop(rl)
        }
        if let tap { CFMachPortInvalidate(tap) }
        var waited = 0.0
        while let t = thread, !t.isFinished, waited < 0.3 {
            Thread.sleep(forTimeInterval: 0.01); waited += 0.01
        }
        tap = nil; runLoopSource = nil; thread = nil; tapRunLoop = nil
        started = false
    }

    deinit { stop() }

    private func report(type: CGEventType, event: CGEvent) {
        let hit = Hit(
            keyCode: event.getIntegerValueField(.keyboardEventKeycode),
            isFlagsChanged: type == .flagsChanged,
            fnFlag: event.flags.contains(.maskSecondaryFn),
            rawFlags: event.flags.rawValue
        )
        onHit(hit)
    }
}

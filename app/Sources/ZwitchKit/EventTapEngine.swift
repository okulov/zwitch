import Foundation
import CoreGraphics
import IOKit.hid
import ApplicationServices
import ZwitchCore

/// Production interception engine on CGEventTap.
///
/// Design:
///  - the tap runs on a DEDICATED thread/run loop, not on main;
///  - the callback does ONLY classification → state machine transition → suppress decision;
///  - fire goes outward asynchronously (delegate.engineDidFire);
///  - no timer in the hot path: hold = elapsed-on-up on a MONOTONIC clock;
///  - on tapDisabled - state machine reset() + health, to avoid a false fire;
///  - lifecycle (start/stop) is synchronized, stop waits for the thread to exit and invalidates the port.
public final class EventTapEngine: InterceptionEngine, @unchecked Sendable {

    public enum Trigger: Sendable {
        case fn, capsLock, rightCommand
        public init(_ kind: TriggerKind) {
            switch kind {
            case .fn: self = .fn
            case .capsLock: self = .capsLock
            case .rightCommand: self = .rightCommand
            }
        }
        /// keyCode of the specific physical key - we tell L/R modifiers apart and
        /// do not confuse them with other keys on flagsChanged. Only for tap-vs-hold (Fn, right ⌘);
        /// Caps Lock goes through CapsTrigger and does not use these values.
        var keyCode: Int64 {
            switch self {
            case .fn: return 63
            case .capsLock: return 57
            case .rightCommand: return 54   // left command = 55
            }
        }
        /// Mask for HOLDING this specific key. For Fn it is the shared maskSecondaryFn (there is only one Fn).
        /// For Right ⌘ it is the device-dependent bit of the RIGHT cmd (NX_DEVICERCMDKEYMASK=0x10),
        /// otherwise with the left ⌘ held the shared maskCommand cannot track the right one's up.
        var heldMask: UInt64 {
            switch self {
            case .fn: return CGEventFlags.maskSecondaryFn.rawValue   // 0x800000
            case .capsLock: return CGEventFlags.maskAlphaShift.rawValue
            case .rightCommand: return 0x10                          // NX_DEVICERCMDKEYMASK
            }
        }
    }

    public enum Suppress: Sendable { case none, tap }

    private let trigger: Trigger
    private let suppress: Suppress
    private let holdTimeoutNanos: UInt64
    private weak var delegate: InterceptionEngineDelegate?

    // hot-path state - mutated ONLY on the tap thread
    private var sm = TriggerStateMachine()
    private var doubleShift = DoubleShift()
    private var clickCount: UInt32 = 0
    public var onDoubleShift: (@Sendable (UInt64) -> Void)?
    private var triggerHeld = false
    private var pendingSinceNanos: UInt64 = 0

    // lifecycle - under lifecycleLock
    private let lifecycleLock = NSLock()
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var thread: Thread?
    private var tapRunLoop: CFRunLoop?
    private var started = false

    private let healthLock = NSLock()
    private var _health: EngineHealth = .noInputMonitoring
    public var health: EngineHealth {
        healthLock.lock(); defer { healthLock.unlock() }; return _health
    }
    /// Push notification about a health change. Called from an arbitrary thread -
    /// the receiver must hop to main itself (see AppController).
    public var onHealthChange: (@Sendable (EngineHealth) -> Void)?

    private func setHealth(_ h: EngineHealth) {
        healthLock.lock(); let changed = _health != h; _health = h; healthLock.unlock()
        if changed { onHealthChange?(h) }
    }

    public init(trigger: Trigger,
                suppress: Suppress = .tap,
                holdTimeoutMs: Int = 300,
                delegate: InterceptionEngineDelegate) {
        self.trigger = trigger
        self.suppress = suppress
        self.holdTimeoutNanos = UInt64(max(0, holdTimeoutMs)) * 1_000_000
        self.delegate = delegate
    }

    public enum EngineError: Error { case alreadyStarted, noInputMonitoring, noAccessibility, tapCreationFailed }

    public func start() throws {
        lifecycleLock.lock(); defer { lifecycleLock.unlock() }
        guard !started else { throw EngineError.alreadyStarted }

        // Accessibility is needed to create a session tap at all.
        let axTrusted = AXIsProcessTrusted()
        let imGranted = CGPreflightListenEventAccess()
        NSLog("Zwitch[engine] start: AXIsProcessTrusted=\(axTrusted) listenEventAccess=\(imGranted)")
        guard axTrusted else {
            NSLog("Zwitch[engine] BAIL: no Accessibility - tapCreate is not called, Input Monitoring will not be registered")
            setHealth(.noAccessibility); throw EngineError.noAccessibility
        }

        // fresh state machine on every start
        sm.reset(); doubleShift = DoubleShift(); triggerHeld = false; pendingSinceNanos = 0

        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            let engine = Unmanaged<EventTapEngine>.fromOpaque(userInfo!).takeUnretainedValue()
            return engine.handle(type: type, event: event)
        }

        // IMPORTANT: the tapCreate attempt itself registers the app in the Input Monitoring list.
        // So we do NOT gate on IOHIDCheckAccess beforehand - otherwise the app would not get there.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            // Accessibility is granted but the tap was not created → almost certainly no Input Monitoring.
            // The app is already registered in the list by then - the user can enable it.
            NSLog("Zwitch[engine] tapCreate=NULL → no Input Monitoring (app should appear in the list)")
            setHealth(.noInputMonitoring); throw EngineError.noInputMonitoring
        }
        NSLog("Zwitch[engine] tapCreate OK - tap created, engine starting")
        self.tap = tap

        // Readiness semaphore: the thread sets tapRunLoop/runLoopSource BEFORE start() returns.
        // Otherwise stop()/recreate in the "thread has not written the fields yet" window would read them as nil under
        // lifecycleLock and skip CFRunLoopStop → an orphaned thread plus a live tap (double
        // interception). The wait is capped in case the thread hangs.
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [weak self] in
            guard let self, let tap = self.tap else { ready.signal(); return }
            let rl = CFRunLoopGetCurrent()
            self.tapRunLoop = rl
            let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            self.runLoopSource = src
            CFRunLoopAddSource(rl, src, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            self.setHealth(.active)
            ready.signal()   // fields are set, tap is enabled - start() may return
            CFRunLoopRun()   // runs until stop() calls CFRunLoopStop
        }
        thread.name = "zwitch.eventtap"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        started = true
        thread.start()
        _ = ready.wait(timeout: .now() + 1.0)   // wait for the thread to be ready (with a cap)
    }

    public func stop() {
        lifecycleLock.lock(); defer { lifecycleLock.unlock() }
        guard started else { return }
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let rl = tapRunLoop {
            if let src = runLoopSource { CFRunLoopRemoveSource(rl, src, .commonModes) }
            CFRunLoopStop(rl)
        }
        if let tap { CFMachPortInvalidate(tap) }
        // Bounded wait for the thread to exit - so the old tap does not overlap with the new one on
        // recreate (otherwise double interception is possible). Cap ~300 ms so we do not hang.
        var waited = 0.0
        while let t = thread, !t.isFinished, waited < 0.3 {
            Thread.sleep(forTimeInterval: 0.01); waited += 0.01
        }
        tap = nil; runLoopSource = nil; thread = nil; tapRunLoop = nil
        started = false
        setHealth(.noInputMonitoring)
    }

    deinit { stop() }

    // MARK: - hot path (tap thread)

    private func observeShift(_ type: CGEventType, _ event: CGEvent) {
        guard type == .flagsChanged,
              event.flags.isDisjoint(with: [.maskControl, .maskCommand, .maskAlternate, .maskSecondaryFn])
        else { doubleShift = DoubleShift(); return }
        let side: DoubleShift.Side
        switch event.getIntegerValueField(.keyboardEventKeycode) {
        case 56: side = .left
        case 60: side = .right
        default: doubleShift = DoubleShift(); return
        }
        // Disqualify Shift-click selection without installing a mouse tap.
        let clicks = CGEventSource.counterForEventType(.combinedSessionState, eventType: .leftMouseDown)
        if clicks != clickCount { doubleShift = DoubleShift(); clickCount = clicks }
        let edge: DoubleShift.Event = event.flags.contains(.maskShift) ? .down(side) : .up(side)
        let now = DispatchTime.now().uptimeNanoseconds
        if doubleShift.handle(edge, at: now / 1_000_000) { onDoubleShift?(now) }
    }

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            sm.reset(); doubleShift = DoubleShift(); triggerHeld = false
            // Re-enable the tap and VERIFY it actually came alive. On timeout, enable works.
            // If the system killed the tap for good (lost permissions etc.), enable will not help:
            // we leave .tapDisabled and AppController recreates the engine (tick).
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
                setHealth(CGEvent.tapIsEnabled(tap: tap) ? .active : .tapDisabled)
            } else {
                setHealth(.tapDisabled)
            }
            return Unmanaged.passUnretained(event)
        }

        observeShift(type, event)

        // Caps Lock: while the engine runs, KeyRemapper remaps it to F18, and clean keyDown/keyUp
        // arrive here. The decision (fire/swallow) is in CapsTrigger (Core, under tests).
        // tap-vs-hold does not apply to this branch.
        if trigger == .capsLock {
            let kind: KeyEventKind
            switch type {
            case .keyDown: kind = .keyDown
            case .keyUp: kind = .keyUp
            case .flagsChanged: kind = .flagsChanged
            default: kind = .other
            }
            let decision = CapsTrigger.decide(
                kind: kind,
                keyCode: event.getIntegerValueField(.keyboardEventKeycode),
                isAutorepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0)
            if decision.fire { delegate?.engineDidFire() }   // engineDidFire hops to main itself (TIS-safe)
            if decision.suppress && suppress == .tap { return nil }
            return Unmanaged.passUnretained(event)
        }

        let nowNanos = DispatchTime.now().uptimeNanoseconds   // monotonic clock
        var smEvent: TriggerEvent?

        if type == .flagsChanged {
            // gating by keyCode + device mask of the SPECIFIC key (L/R handled correctly)
            if event.getIntegerValueField(.keyboardEventKeycode) == trigger.keyCode {
                let nowHeld = (event.flags.rawValue & trigger.heldMask) != 0
                if nowHeld && !triggerHeld { smEvent = .triggerDown }
                else if !nowHeld && triggerHeld { smEvent = .triggerUp }
                triggerHeld = nowHeld
            }
        } else {
            smEvent = .otherKey   // keyDown/keyUp of any key
        }

        var action: TriggerAction = .none
        if let e = smEvent {
            if e == .triggerDown { pendingSinceNanos = nowNanos }
            if e == .triggerUp, nowNanos &- pendingSinceNanos > holdTimeoutNanos {
                _ = sm.handle(.timeout)   // hold longer than the timeout → not a tap
            }
            action = sm.handle(e)
        }

        if action == .fire {
            delegate?.engineDidFire()   // engineDidFire hops to main itself (TIS-safe)
            if suppress == .tap { return nil }
        }
        return Unmanaged.passUnretained(event)
    }
}

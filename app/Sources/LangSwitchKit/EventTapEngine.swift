import Foundation
import CoreGraphics
import IOKit.hid
import ApplicationServices
import LangSwitchCore

/// Production-движок перехвата на CGEventTap.
///
/// Дизайн по ревью Codex:
///  - tap живёт на ВЫДЕЛЕННОМ потоке/run loop, не на main;
///  - callback делает ТОЛЬКО: классификацию события → переход автомата → решение suppress.
///    Никаких TIS / UI / логов на горячем пути;
///  - fire уходит наружу async (delegate.engineDidFire) на отдельной очереди;
///  - таймера в hot path нет: удержание определяем сравнением elapsed на triggerUp;
///  - на пересоздании tap (tapDisabled) автомат reset() — нет ложного fire.
public final class EventTapEngine: InterceptionEngine, @unchecked Sendable {

    public enum Trigger: Sendable {
        case fn, capsLock, rightCommand
        var flag: CGEventFlags {
            switch self {
            case .fn: return .maskSecondaryFn
            case .capsLock: return .maskAlphaShift
            case .rightCommand: return .maskCommand
            }
        }
    }

    public enum Suppress: Sendable { case none, tap }   // tap — глотаем триггер на чистом tap

    private let trigger: Trigger
    private let suppress: Suppress
    private let holdTimeout: CFTimeInterval
    private weak var delegate: InterceptionEngineDelegate?

    // состояние горячего пути — мутируется ТОЛЬКО на потоке tap'а
    private var sm = TriggerStateMachine()
    private var triggerHeld = false
    private var pendingSince: CFTimeInterval = 0

    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var thread: Thread?
    private var tapRunLoop: CFRunLoop?

    private let fireQueue = DispatchQueue(label: "langswitch.fire")
    private var _health: EngineHealth = .noInputMonitoring
    private let healthLock = NSLock()

    public var health: EngineHealth {
        healthLock.lock(); defer { healthLock.unlock() }
        return _health
    }
    private func setHealth(_ h: EngineHealth) {
        healthLock.lock(); _health = h; healthLock.unlock()
    }

    public init(trigger: Trigger,
                suppress: Suppress = .tap,
                holdTimeoutMs: Int = 300,
                delegate: InterceptionEngineDelegate) {
        self.trigger = trigger
        self.suppress = suppress
        self.holdTimeout = CFTimeInterval(holdTimeoutMs) / 1000.0
        self.delegate = delegate
    }

    public enum EngineError: Error { case tapCreationFailed }

    public func start() throws {
        // проверка прав до создания потока
        guard IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted else {
            setHealth(.noInputMonitoring); throw EngineError.tapCreationFailed
        }
        guard AXIsProcessTrusted() else {
            setHealth(.noAccessibility); throw EngineError.tapCreationFailed
        }

        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            let engine = Unmanaged<EventTapEngine>.fromOpaque(userInfo!).takeUnretainedValue()
            return engine.handle(type: type, event: event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            setHealth(.noAccessibility)
            throw EngineError.tapCreationFailed
        }
        self.tap = tap

        // выделенный поток с собственным run loop
        let thread = Thread { [weak self] in
            guard let self, let tap = self.tap else { return }
            let rl = CFRunLoopGetCurrent()
            self.tapRunLoop = rl
            let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            self.runLoopSource = src
            CFRunLoopAddSource(rl, src, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            self.setHealth(.active)
            CFRunLoopRun()
        }
        thread.name = "langswitch.eventtap"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    public func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let rl = tapRunLoop { CFRunLoopStop(rl) }
        tap = nil; runLoopSource = nil; thread = nil; tapRunLoop = nil
    }

    // MARK: - hot path (поток tap'а)

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // живучесть: tap отключён системой → reset автомата + re-enable
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            sm.reset()
            triggerHeld = false
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        let now = CFAbsoluteTimeGetCurrent()
        var smEvent: TriggerEvent?

        if type == .flagsChanged {
            let nowHeld = event.flags.contains(trigger.flag)
            if nowHeld && !triggerHeld { smEvent = .triggerDown }
            else if !nowHeld && triggerHeld { smEvent = .triggerUp }
            triggerHeld = nowHeld
        } else {
            smEvent = .otherKey
        }

        var action: TriggerAction = .none
        if let e = smEvent {
            if e == .triggerDown { pendingSince = now }
            // elapsed-on-up: удержание дольше таймаута дисквалифицируем без таймера
            if e == .triggerUp && (now - pendingSince) > holdTimeout {
                _ = sm.handle(.timeout)
            }
            action = sm.handle(e)
        }

        if action == .fire {
            // наружу — вне горячего пути
            fireQueue.async { [weak self] in self?.delegate?.engineDidFire() }
            if suppress == .tap { return nil }   // глотаем триггер только на чистом tap
        }
        return Unmanaged.passUnretained(event)
    }
}

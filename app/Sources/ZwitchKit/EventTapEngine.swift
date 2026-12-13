import Foundation
import CoreGraphics
import IOKit.hid
import ApplicationServices
import ZwitchCore

/// Production-движок перехвата на CGEventTap.
///
/// Дизайн (ревью Codex):
///  - tap на ВЫДЕЛЕННОМ потоке/run loop, не на main;
///  - callback делает ТОЛЬКО классификацию → переход автомата → решение suppress;
///  - fire уходит наружу async (delegate.engineDidFire);
///  - таймера в hot path нет: удержание = elapsed-on-up по МОНОТОННЫМ часам;
///  - на tapDisabled — reset() автомата + health, чтобы не было ложного fire;
///  - lifecycle (start/stop) синхронизирован, stop ждёт выхода потока и invalidate'ит порт.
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
        /// keyCode конкретной физической клавиши — различаем L/R модификаторы и
        /// не путаем с другими клавишами на flagsChanged. Только для tap-vs-hold (Fn, правый ⌘);
        /// Caps Lock идёт через CapsTrigger и эти значения не использует.
        var keyCode: Int64 {
            switch self {
            case .fn: return 63
            case .capsLock: return 57
            case .rightCommand: return 54   // left command = 55
            }
        }
        /// Маска УДЕРЖАНИЯ именно этой клавиши. Для Fn — общий maskSecondaryFn (Fn один).
        /// Для Right ⌘ — device-dependent бит ПРАВОГО cmd (NX_DEVICERCMDKEYMASK=0x10),
        /// иначе при зажатом левом ⌘ общий maskCommand не даёт отследить up правого.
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

    // hot-path state — мутируется ТОЛЬКО на потоке tap'а
    private var sm = TriggerStateMachine()
    private var triggerHeld = false
    private var pendingSinceNanos: UInt64 = 0

    // lifecycle — под lifecycleLock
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
    /// Push-уведомление о смене health. Вызывается с произвольного потока —
    /// получатель обязан сам сделать hop на main (см. AppController).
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

        // Accessibility нужен, чтобы вообще создать session tap.
        let axTrusted = AXIsProcessTrusted()
        let imGranted = CGPreflightListenEventAccess()
        NSLog("Zwitch[engine] start: AXIsProcessTrusted=\(axTrusted) listenEventAccess=\(imGranted)")
        guard axTrusted else {
            NSLog("Zwitch[engine] BAIL: нет Accessibility — tapCreate не вызывается, IM не зарегистрируется")
            setHealth(.noAccessibility); throw EngineError.noAccessibility
        }

        // свежее состояние автомата на каждый запуск
        sm.reset(); triggerHeld = false; pendingSinceNanos = 0

        let mask: CGEventMask =
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            let engine = Unmanaged<EventTapEngine>.fromOpaque(userInfo!).takeUnretainedValue()
            return engine.handle(type: type, event: event)
        }

        // ВАЖНО: сама попытка tapCreate регистрирует приложение в списке Input Monitoring.
        // Поэтому НЕ гейтим по IOHIDCheckAccess заранее — иначе оно туда не попадёт.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else {
            // Accessibility есть, а tap не создался → почти наверняка нет Input Monitoring.
            // Приложение при этом уже зарегистрировано в списке — юзер сможет включить.
            NSLog("Zwitch[engine] tapCreate=NULL → нет Input Monitoring (app должен появиться в списке)")
            setHealth(.noInputMonitoring); throw EngineError.noInputMonitoring
        }
        NSLog("Zwitch[engine] tapCreate OK — tap создан, движок стартует")
        self.tap = tap

        // Семафор готовности: поток проставляет tapRunLoop/runLoopSource ДО возврата start().
        // Иначе stop()/recreate в окне «поток ещё не записал поля» прочёл бы их как nil под
        // lifecycleLock и пропустил CFRunLoopStop → осиротевший поток + живой tap (двойной
        // перехват). Кэп ожидания — на случай зависшего потока.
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
            ready.signal()   // поля установлены, tap включён — start() может возвращаться
            CFRunLoopRun()   // крутится, пока stop() не вызовет CFRunLoopStop
        }
        thread.name = "zwitch.eventtap"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        started = true
        thread.start()
        _ = ready.wait(timeout: .now() + 1.0)   // дождаться готовности потока (с кэпом)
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
        // Ограниченное ожидание выхода потока — чтобы старый tap не пересёкся с новым при
        // recreate (иначе возможен двойной перехват). Кэп ~300мс, чтобы не зависнуть.
        var waited = 0.0
        while let t = thread, !t.isFinished, waited < 0.3 {
            Thread.sleep(forTimeInterval: 0.01); waited += 0.01
        }
        tap = nil; runLoopSource = nil; thread = nil; tapRunLoop = nil
        started = false
        setHealth(.noInputMonitoring)
    }

    deinit { stop() }

    // MARK: - hot path (поток tap'а)

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            sm.reset(); triggerHeld = false
            // Пере-включаем tap и СВЕРЯЕМ, что он реально ожил. На timeout enable срабатывает.
            // Если система вырубила tap насовсем (потеря прав и т.п.) — enable не поможет:
            // оставляем .tapDisabled, AppController пересоздаст движок (tick).
            if let tap {
                CGEvent.tapEnable(tap: tap, enable: true)
                setHealth(CGEvent.tapIsEnabled(tap: tap) ? .active : .tapDisabled)
            } else {
                setHealth(.tapDisabled)
            }
            return Unmanaged.passUnretained(event)
        }

        // Caps Lock: пока движок работает, KeyRemapper переназначает его на F18, и сюда
        // приходят чистые keyDown/keyUp. Решение (стрелять/глотать) — в CapsTrigger (Core, под тестами).
        // tap-vs-hold к этой ветке не применим.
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
            if decision.fire { delegate?.engineDidFire() }   // engineDidFire сам делает hop на main (TIS-safe)
            if decision.suppress && suppress == .tap { return nil }
            return Unmanaged.passUnretained(event)
        }

        let nowNanos = DispatchTime.now().uptimeNanoseconds   // монотонные часы
        var smEvent: TriggerEvent?

        if type == .flagsChanged {
            // gating по keyCode + device-маске КОНКРЕТНОЙ клавиши (L/R корректно)
            if event.getIntegerValueField(.keyboardEventKeycode) == trigger.keyCode {
                let nowHeld = (event.flags.rawValue & trigger.heldMask) != 0
                if nowHeld && !triggerHeld { smEvent = .triggerDown }
                else if !nowHeld && triggerHeld { smEvent = .triggerUp }
                triggerHeld = nowHeld
            }
        } else {
            smEvent = .otherKey   // keyDown/keyUp любой клавиши
        }

        var action: TriggerAction = .none
        if let e = smEvent {
            if e == .triggerDown { pendingSinceNanos = nowNanos }
            if e == .triggerUp, nowNanos &- pendingSinceNanos > holdTimeoutNanos {
                _ = sm.handle(.timeout)   // удержание дольше таймаута → не tap
            }
            action = sm.handle(e)
        }

        if action == .fire {
            delegate?.engineDidFire()   // engineDidFire сам делает hop на main (TIS-safe)
            if suppress == .tap { return nil }
        }
        return Unmanaged.passUnretained(event)
    }
}

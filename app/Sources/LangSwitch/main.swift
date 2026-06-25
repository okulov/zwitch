// LangSwitch — headless production kernel (меню-бар shell появится позже).
// Создаёт EventTapEngine на отдельном потоке, переключает раскладку вне hot path,
// проверяет, свободен ли Globe. Это перенос spike-харнеса в продакшн-ядро.

import Foundation
import LangSwitchCore
import LangSwitchKit

func log(_ s: String) { FileHandle.standardError.write(Data((s + "\n").utf8)) }

// делегат: на fire — переключаем раскладку (вне горячего пути движка)
final class Kernel: InterceptionEngineDelegate, @unchecked Sendable {
    let switcher: InputSourceSwitcher
    init(switcher: InputSourceSwitcher) { self.switcher = switcher }
    func engineDidFire() {
        let r = switcher.switchNext()
        log("switch → \(r.requested ?? "nil") actual=\(r.actual ?? "nil") ok=\(r.ok)")
    }
}

// --- настройка ---
var trigger: EventTapEngine.Trigger = .fn
if let i = CommandLine.arguments.firstIndex(of: "--trigger"),
   i + 1 < CommandLine.arguments.count {
    switch CommandLine.arguments[i + 1] {
    case "caps": trigger = .capsLock
    case "rightcmd": trigger = .rightCommand
    default: trigger = .fn
    }
}

let enabled = InputSourceSwitcher.enabledSelectableSourceIDs()
guard enabled.count >= 2 else {
    log("Нужно ≥2 enabled раскладки. Найдено: \(enabled)"); exit(2)
}
log("Раскладки: \(enabled.prefix(4))")

// Globe-проверка (для Fn-триггера обязательно Do Nothing)
let globe = GlobeKeyManager()
if trigger == .fn && !globe.isGlobeFree() {
    log("⚠ Globe НЕ свободен (AppleFnUsageType != 0) — при тапе будет лезть системное поведение.")
    log("  Освободить можно через GlobeKeyManager.freeGlobe() с согласия пользователя (+verify).")
}

let switcher = InputSourceSwitcher(sourceIDs: Array(enabled.prefix(2)))
let kernel = Kernel(switcher: switcher)
let engine = EventTapEngine(trigger: trigger, suppress: .tap, holdTimeoutMs: 300, delegate: kernel)

do {
    try engine.start()
    log("engine started, health=\(engine.health). Ctrl+C для выхода.")
} catch {
    log("Старт не удался: health=\(engine.health) (\(error)). Нужны Accessibility + Input Monitoring.")
    exit(3)
}

let sig = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sig.setEventHandler { engine.stop(); log("stopped"); exit(0) }
sig.resume()
signal(SIGINT, SIG_IGN)

RunLoop.main.run()

import Foundation
import LangSwitchCore

/// Делегат движка, владеющий InputSourceSwitcher. Живёт ВНЕ main actor:
/// engineDidFire() приходит на serial fireQueue движка — переключаем раскладку прямо здесь
/// (serial-контекст, TIS-safe), а результат отдаём наружу через main-actor callback.
public final class SwitchController: InterceptionEngineDelegate, @unchecked Sendable {
    private let switcher: InputSourceSwitcher
    private let onSwitch: @Sendable (InputSourceSwitcher.Result) -> Void

    public init(switcher: InputSourceSwitcher,
                onSwitch: @escaping @Sendable (InputSourceSwitcher.Result) -> Void) {
        self.switcher = switcher
        self.onSwitch = onSwitch
    }

    public func engineDidFire() {
        // TIS (TISSelectInputSource/TISCopyCurrentKeyboardInputSource) ОБЯЗАН вызываться
        // на главном потоке — внутри dispatch_assert_queue(main). Иначе краш (особенно
        // когда открыто окно, TIS уходит в islGetInputSourceListWithAdditions).
        DispatchQueue.main.async { [self] in
            let result = switcher.switchNext()
            onSwitch(result)
        }
    }
}

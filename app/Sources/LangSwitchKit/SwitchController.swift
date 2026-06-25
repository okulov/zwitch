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
        let result = switcher.switchNext()
        onSwitch(result)
    }
}

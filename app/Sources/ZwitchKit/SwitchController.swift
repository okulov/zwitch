import Foundation
import ZwitchCore

/// Engine delegate that owns InputSourceSwitcher. Lives OUTSIDE the main actor:
/// engineDidFire() arrives directly from the tap thread - we hop to main immediately
/// (TIS MUST be called on main), switch there and return the result via callback.
public final class SwitchController: InterceptionEngineDelegate, @unchecked Sendable {
    private let switcher: InputSourceSwitcher
    private let onSwitch: @Sendable (InputSourceSwitcher.Result) -> Void

    public init(switcher: InputSourceSwitcher,
                onSwitch: @escaping @Sendable (InputSourceSwitcher.Result) -> Void) {
        self.switcher = switcher
        self.onSwitch = onSwitch
    }

    public func engineDidFire() {
        // TIS (TISSelectInputSource/TISCopyCurrentKeyboardInputSource) MUST be called
        // on the main thread - inside dispatch_assert_queue(main). Otherwise it crashes (especially
        // when a window is open, TIS goes into islGetInputSourceListWithAdditions).
        DispatchQueue.main.async { [self] in
            let result = switcher.switchNext()
            onSwitch(result)
        }
    }
}

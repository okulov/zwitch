/// Чистая логика состояния перехвата — единственный источник правды для:
///  - какой EngineHealth показывать,
///  - должен ли движок быть запущен (reconcile).
/// Вынесено из AppController и НАКРЫТО тестами: именно эту логику мы много раз ломали.

public struct EngineInputs: Equatable, Sendable {
    public var hasAccessibility: Bool
    public var layoutCount: Int
    public var triggerIsFn: Bool
    public var globeFree: Bool
    public var userEnabled: Bool      // пользователь не выключал вручную
    public var isRunning: Bool        // движок фактически запущен
    public var tapDisabled: Bool      // система отключила tap
    public var secureInput: Bool      // активен Secure Input

    public init(hasAccessibility: Bool, layoutCount: Int, triggerIsFn: Bool,
                globeFree: Bool, userEnabled: Bool, isRunning: Bool,
                tapDisabled: Bool, secureInput: Bool) {
        self.hasAccessibility = hasAccessibility
        self.layoutCount = layoutCount
        self.triggerIsFn = triggerIsFn
        self.globeFree = globeFree
        self.userEnabled = userEnabled
        self.isRunning = isRunning
        self.tapDisabled = tapDisabled
        self.secureInput = secureInput
    }
}

public enum EngineState {
    /// Блокер: перехват НЕ должен работать (нет прав / <2 раскладок / Fn при занятом Globe).
    public static func isBlocked(_ i: EngineInputs) -> Bool {
        !i.hasAccessibility || i.layoutCount < 2 || (i.triggerIsFn && !i.globeFree)
    }

    /// Должен ли движок быть запущен (для reconcile): хочет пользователь и нет блокера.
    public static func shouldRun(_ i: EngineInputs) -> Bool {
        i.userEnabled && !isBlocked(i)
    }

    /// Итоговый статус для UI.
    public static func health(_ i: EngineInputs) -> EngineHealth {
        if !i.hasAccessibility            { return .noAccessibility }
        if i.layoutCount < 2              { return .needsLayouts }
        if i.triggerIsFn && !i.globeFree  { return .globeNotFree }
        if !i.userEnabled                 { return .disabled }
        if !i.isRunning                   { return .tapDisabled }   // хотели запустить, но не вышло
        if i.tapDisabled                  { return .tapDisabled }
        if i.secureInput                  { return .secureInput }
        return .active
    }
}

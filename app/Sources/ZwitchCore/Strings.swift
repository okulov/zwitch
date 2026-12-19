import Foundation

/// In-app localization (EN by default, switchable in settings).
/// A manual table instead of the system locale - to support in-app language switching
/// independent of the system language.
public struct Strings: Sendable {
    public let ru: Bool

    public init(_ lang: AppLanguage) {
        switch lang {
        case .en: ru = false
        case .ru: ru = true
        case .system:
            ru = (Locale.current.language.languageCode?.identifier == "ru")
        }
    }

    private func s(_ en: String, _ ruText: String) -> String { ru ? ruText : en }

    // Settings draws its own dot. The system menu needs an inline marker.
    public func statusLine(_ health: EngineHealth, trigger: TriggerKind? = nil) -> String {
        let marker = switch health {
        case .active: "🟢"
        case .disabled: "⚪️"
        default: "🟠"
        }
        return "\(marker) \(statusText(health, trigger: trigger))"
    }

    public func statusText(_ health: EngineHealth, trigger: TriggerKind?) -> String {
        let state = switch health {
        case .active: s("Active", "Активно")
        case .disabled: s("Disabled", "Выключено")
        case .needsLayouts: s("Need ≥2 layouts", "Нужно ≥2 раскладок")
        case .noInputMonitoring: s("Needs Input Monitoring", "Нужен Input Monitoring")
        case .noAccessibility: s("Needs Accessibility", "Нужен Accessibility")
        case .tapDisabled: s("Tap disabled by system", "Перехват отключён системой")
        case .globeNotFree: s("Globe key occupied", "Globe занят системой")
        case .secureInput: s("Secure Input active", "Secure Input активен")
        }
        guard let trigger else { return state }
        let key = switch trigger {
        case .fn: "Fn"
        case .capsLock: "Caps Lock"
        case .rightCommand: "Right ⌘"
        }
        return "\(state) (\(key))"
    }

    // actions
    public var requestInputMonitoring: String { s("① Request Input Monitoring", "① Запросить Input Monitoring") }
    public var requestAccessibility: String   { s("② Request Accessibility", "② Запросить Accessibility") }
    public var openSettingsEllipsis: String   { s("   Open settings…", "   Открыть настройки…") }
    public var needLayoutsHint: String        { s("Enable ≥2 layouts in macOS", "Включите ≥2 раскладок в системе") }
    public var openKeyboardSettings: String   { s("   Open keyboard settings…", "   Открыть настройки клавиатуры…") }
    public var freeGlobe: String              { s("Free Globe key (Fn → Do Nothing)", "Освободить Globe (Fn → Do Nothing)") }
    public var checkAndEnable: String         { s("↻ Check and enable", "↻ Проверить и включить") }
    public var settingsEllipsis: String       { s("Settings…", "Настройки…") }
    public var enable: String                 { s("Enable", "Включить") }
    public var disable: String                { s("Disable", "Выключить") }
    public var quit: String                   { s("Quit", "Выйти") }

    // labels
    public func layoutsLabel(_ list: String) -> String { s("Layouts: \(list)", "Раскладки: \(list)") }

    // settings
    public var settingsTitle: String          { s("Zwitch Settings", "Настройки Zwitch") }
    public var triggerKey: String             { s("Trigger key", "Клавиша-триггер") }
    public var doubleShift: String            { s("Double-tap Shift to fix the layout", "Исправлять раскладку двойным нажатием Shift") }
    public var doubleShiftHint: String        { s("Correct the selection or the last word before the cursor.", "Исправляет выделенный текст или последнее слово перед курсором.") }
    public var layoutsHeader: String          { s("Layouts in cycle (≥2, switch order)", "Раскладки в цикле (≥2, порядок переключения)") }
    public var selectAtLeastTwo: String       { s("Select at least 2 layouts", "Выбери минимум 2 раскладки") }
    public var done: String                   { s("Done", "Готово") }
    public var language: String               { s("Language", "Язык") }
    public var launchAtLogin: String          { s("Launch at login", "Запускать при входе") }
    public var showMenuBarIcon: String        { s("Show icon in menu bar", "Показывать иконку в меню-баре") }
    public var showCurrentLayout: String      { s("Show the current layout instead of the icon", "Показывать текущую раскладку вместо иконки") }
    public var showInputMenu: String          { s("Show extra Input menu commands", "Дополнительные команды меню ввода") }
    public var showMenuBarIconHint: String    { s("To bring it back, open Zwitch again.", "Чтобы вернуть иконку, снова откройте Zwitch.") }
    public var switching: String              { s("Layout switching", "Переключение раскладки") }
    public var configure: String              { s("Set Up…", "Настроить…") }
    public var retry: String                  { s("Retry", "Повторить") }
    public var permissions: String            { s("Permissions", "Доступы") }

    // Input source labels are independent of the app language.
    static let russianLayout = "РУ"

    // Input menu
    public var showInputSourceName: String   { s("Show Input Source Name", "Показывать имя источника ввода") }
    public var keyboardSettings: String      { s("Open Keyboard Settings…", "Открыть настройки клавиатуры…") }

    // updates
    public var updatesHeader: String          { s("Updates", "Обновления") }
    public var checkAutomatically: String     { s("Check for updates automatically", "Проверять обновления автоматически") }
    public var checkNow: String               { s("Check Now", "Проверить сейчас") }
    public var checkForUpdatesEllipsis: String { s("Check for Updates…", "Проверить обновления…") }
    public func updateAvailable(_ version: String) -> String {
        s("Update available: \(version)…", "Доступно обновление \(version)…")
    }
    public func updateReady(_ version: String, installed: String) -> String {
        s("Version \(version) is available (you have \(installed))", "Доступна версия \(version), установлена \(installed)")
    }
    public var installUpdateEllipsis: String  { s("Install…", "Установить…") }

    // key tester
    public var keyTester: String              { s("Key tester", "Тест клавиш") }
    public var keyTesterHint: String          { s("Press a key — see if macOS reports it", "Нажми клавишу — видит ли её macOS") }
    public var keyTesterStart: String         { s("Start test", "Начать тест") }
    public var keyTesterStop: String          { s("Stop", "Стоп") }
    public var keyTesterWaiting: String       { s("waiting for a key…", "жду нажатия…") }

    // onboarding
    public var onboardingTitle: String        { s("Set up Zwitch", "Настройка Zwitch") }
    public var stepAccessibility: String      { s("Allow Accessibility", "Разреши Accessibility") }
    public var stepAccessibilityHint: String  { s("So Zwitch can see the trigger key.", "Чтобы Zwitch видел клавишу-триггер.") }
    public var stepGlobe: String              { s("Free the Globe key", "Освободи клавишу Globe") }
    public var stepGlobeHint: String          { s("In the opened settings set “Press 🌐 key to” → Do Nothing (applies instantly).", "В открывшихся настройках поставь «Press 🌐 key to» → Do Nothing (применяется сразу).") }
    public var stepLayoutsHint: String        { s("Enable at least 2 layouts in macOS.", "Включи минимум 2 раскладки в macOS.") }
    public var grant: String                  { s("Grant…", "Разрешить…") }
    public var openSettingsBtn: String        { s("Open Settings…", "Открыть настройки…") }
    public var allSet: String                 { s("✓ All set — Zwitch is active.", "✓ Готово — Zwitch активен.") }
    public var onboardingClose: String        { s("Close", "Закрыть") }
    public var done2: String                  { s("Done", "Готово") }

    public var langEnglish: String            { s("English", "English") }
    public var langRussian: String            { s("Russian", "Русский") }
    public var langSystem: String             { s("System", "Системный") }
}

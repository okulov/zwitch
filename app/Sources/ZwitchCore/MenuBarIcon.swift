/// Маппинг состояния движка → имя SF Symbol для иконки меню-бара.
/// Вынесено отдельно и покрыто тестом-валидатором: невалидный символ делает
/// иконку меню-бара невидимой («ничего не происходит»), поэтому каждое имя
/// обязано существовать в системном каталоге SF Symbols.
public enum MenuBarIcon {
    public static func symbolName(for health: EngineHealth) -> String {
        switch health {
        case .active:
            return "keyboard.fill"
        case .disabled:
            return "keyboard"                        // нейтрально: выключено пользователем
        default:
            return "exclamationmark.triangle.fill"   // валидный символ-предупреждение
        }
    }
}

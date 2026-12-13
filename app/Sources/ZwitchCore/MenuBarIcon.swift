/// Маппинг состояния движка → имя SF Symbol для иконки меню-бара.
/// Вынесено отдельно и покрыто тестом-валидатором: невалидный символ делает
/// иконку меню-бара невидимой («ничего не происходит»), поэтому каждое имя
/// обязано существовать в системном каталоге SF Symbols.
public enum MenuBarIcon {
    /// `updatePending` — найдено обновление: на спокойных состояниях (.active/.disabled)
    /// показываем клавиатуру с бейджем; проблема (в т.ч. secureInput) важнее обновления.
    public static func symbolName(for health: EngineHealth, updatePending: Bool = false) -> String {
        switch health {
        case .active:
            return updatePending ? "keyboard.badge.ellipsis" : "keyboard.fill"
        case .disabled:
            return updatePending ? "keyboard.badge.ellipsis" : "keyboard"   // нейтрально: выключено пользователем
        default:
            return "exclamationmark.triangle.fill"   // валидный символ-предупреждение
        }
    }
}

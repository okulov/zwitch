# Zwitch

> Имя продукта: **Zwitch** (bundle id `com.okulov.zwitch`). Коллизия с платёжкой/UK-app принята осознанно — разные категории; домен будет вида `getzwitch`/`.dev`. Внутренние SwiftPM-модули пока называются `LangSwitch*` — переименуем при необходимости.

macOS-приложение для мгновенного переключения раскладки клавиатуры без задержки по выделенной клавише-триггеру (Fn / Caps Lock / Right Cmd).

**Честно:** это не «замена Karabiner без оговорок», а instant language switcher, который *забирает Globe/Fn под себя* (для Fn-триггера требует Globe = Do Nothing).

- Дистрибуция: direct download + notarization (не App Store).
- Ядро: CGEventTap (userspace) с гейтом-спайком на надёжность Fn-alone; DriverKit как опциональный fallback.
- Переключение через `TISSelectInputSource`.

## Структура
- `docs/plans/2026-06-25-langswitch-design.md` — дизайн (прошёл 3 раунда ревью Codex)
- `spike/` — Шаг 0: измеримый харнес `fnspike` + `RUNBOOK.md` / `RESULTS.md`
- `app/` — production-ядро: `LangSwitchCore` (чистая логика, 17 тестов) + `LangSwitchKit` (CGEventTap/TIS/Globe) + `LangSwitch` (headless kernel; меню-бар shell — позже)

Статус: спайк — lean-to-go (built-in клава, Globe=Do Nothing); production-ядро в работе; финальный go ждёт закрытия gate-пунктов в `spike/RESULTS.md`.

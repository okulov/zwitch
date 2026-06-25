# LangSwitch (рабочее имя)

macOS-приложение для мгновенного переключения раскладки клавиатуры без задержки — упаковка функционала, который раньше собирался вручную на Karabiner-Elements.

- Дистрибуция: direct download + notarization (не App Store).
- Ядро: CGEventTap (userspace) с гейтом-спайком на надёжность Fn-alone; DriverKit как опциональный fallback.
- Переключение через `TISSelectInputSource`.

Дизайн: [`docs/plans/2026-06-25-langswitch-design.md`](docs/plans/2026-06-25-langswitch-design.md)

Статус: дизайн (pre-implementation).

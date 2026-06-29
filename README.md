# Zwitch

> **Агент, начни с [`CLAUDE.md`](CLAUDE.md)** — там точка входа: архитектура, команды,
> «выстраданные факты», статус. Этот README — короткий обзор для человека.

**Zwitch** — macOS-приложение в меню-баре для мгновенного переключения раскладки
клавиатуры по выделенной клавише-триггеру (Fn / 🌐, Caps Lock или правый ⌘). Меняет
активный input source напрямую через `TISSelectInputSource` за ~14 мс — без системной
анимации и без дебаунса Caps Lock.

Bundle id `com.okulov.zwitch`. Сайт: **getzwitch.app**. Дистрибуция: direct-download
(.dmg) + нотаризация, **не** App Store (системный перехват несовместим с песочницей).

**Честно:** это не «замена Karabiner без оговорок», а instant language switcher. Для
триггера Fn требует, чтобы системный Globe был свободен (`AppleFnUsageType = Do Nothing`).

## Структура

- [`CLAUDE.md`](CLAUDE.md) — точка входа для агента (как собрать/подписать/задеплоить, карта модулей, факты)
- [`docs/plans/2026-06-25-langswitch-design.md`](docs/plans/2026-06-25-langswitch-design.md) — дизайн-документ
- [`docs/RELEASE.md`](docs/RELEASE.md) — distribution runbook (Developer ID, нотаризация)
- `spike/` — Шаг 0: харнес `fnspike` + `RUNBOOK.md` / `RESULTS.md` (гейт-метрики)
- `app/` — приложение: `LangSwitchCore` (чистая логика, 38 тестов) + `LangSwitchKit`
  (CGEventTap / TIS / CFPreferences) + `LangSwitch` (меню-бар UI, Settings, онбординг)
- `site/` — лендинг `getzwitch.app`: `index.html`, `install.html` (гайд установки),
  `llms.txt`, `robots.txt`, `sitemap.xml`
- `VERSION` / `CHANGELOG.md` — единый источник версии (бамп: `scripts/bump-version.sh`)

## Статус

- Спайк: **lean-to-go** на built-in клаве при Globe=Do Nothing. Приложение + UI
  валидированы вживую (`ABC ⇄ RussianWin`).
- Сайт живой, DMG раздаётся (пока **ad-hoc**, не нотаризован — ждём верификацию Apple).
- Финальный go блокируют незакрытые пункты в `spike/RESULTS.md` (объём 1000+, матрица
  железа, Secure Input, sleep/wake) — требуют живого человека у Mac.

## Быстрый старт (разработка)

```bash
cd app && swift build && swift test     # 38 тестов
cd app && ./scripts/run-local.sh        # собрать + поставить в /Applications + запустить
./scripts/deploy-site.sh                # деплой сайта (нужен .env)
```

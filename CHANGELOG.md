# Changelog

Все заметные изменения Zwitch. Версия — единый источник в файле `VERSION`
(бамп через `scripts/bump-version.sh`). Формат — [Keep a Changelog](https://keepachangelog.com).

## [Unreleased]
### Added
- Автообновление через Sparkle: проверка раз в сутки (отключается в Settings → Updates), мягкое напоминание - плановая проверка не открывает окно, а показывает бейдж на иконке и пункт меню.
- Скрытие иконки меню-бара: вернуть её можно повторным запуском Zwitch (открывает настройки); проблема (нет прав, Globe занят, tap не работает) или ожидающее обновление показывают иконку автоматически.
- Сайт: текст о приватности упоминает ежедневную проверку обновлений на getzwitch.app.
- Окно онбординга на первом запуске: пошаговая настройка (Accessibility / освобождение
  Globe / ≥2 раскладок) с live-обновлением статуса.
- Фоновый поллинг состояния (3с) — статус в меню и движок всегда свежие.
- Лендинг `getzwitch.app`: SEO (JSON-LD SoftwareApplication + FAQPage, OG/Twitter, sitemap,
  robots) и GEO (`llms.txt`, AI-краулеры), сравнительная таблица, honest-секция установки.
- Единый источник версии: файл `VERSION` + `scripts/bump-version.sh`.
- Репозиторный `CLAUDE.md` (точка входа для агента) + `docs/RELEASE.md` (distribution runbook).
- Оформленное окно DMG: фон со стрелкой «Zwitch → Applications» + раскладка иконок
  (`dmgbuild` + `render-dmg-bg.swift`, layout в `.DS_Store` без Finder/AppleScript).
- Страница `site/install.html` (`/install`): пошаговый гайд установки (EN/RU) с мокапами
  окна DMG и онбординга. Кнопки Download на главной стартуют загрузку и открывают `/install`
  с баннером «Download started»; ссылки «Install guide →».

### Changed
- Освобождение Globe — только через System Settings (программная запись не применяется live).
- Флоу установки на сайте под macOS 15+/26 (Privacy & Security → «Open Anyway»).

### Fixed
- Caps Lock-триггер переключал непредсказуемо (на зажатии, иногда дважды или не переключал) из-за конфликта с системным «Caps Lock → ABC» и неверной модели событий. Теперь Caps Lock переназначается на F18, пока Zwitch работает, и переключение происходит ровно один раз на нажатие.
- Невидимая иконка меню-бара (невалидный SF Symbol) + регресс-тест символов.
- Утечка ссылки на онбординг-окно при закрытии крестиком.
- Stale-чтение `AppleFnUsageType` (добавлен `CFPreferencesAppSynchronize`).
- CPU в простое ~0.8% → ~0.02%: фоновый поллинг переприсваивал `@Published` теми же
  значениями, и SwiftUI каждые 3 с перерисовывал иконку меню-бара. Теперь присваиваем
  только при изменении; `lastSwitch` больше не `@Published` (перерисовка на каждом свитче).

## [0.1.0] — 2026-06-26
### Added
- Первая сборка: мгновенное переключение раскладки по триггеру (Fn / 🌐, Caps Lock,
  правый ⌘) через `TISSelectInputSource`, меню-бар UI, Settings, key-tester.
- Спайк `fnspike`: подтверждён lean-to-go на built-in клаве при Globe=Do Nothing
  (latency p95≈12–17 мс, 0 double-fire).

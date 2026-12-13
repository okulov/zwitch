#!/bin/bash
# Единый бамп версии. Источник правды — файл VERSION в корне.
# Обновляет VERSION и синхронит сайт (site/index.html, site/install.html, site/ru/install.html).
# site/ru/index.html не трогаем: он генерируется из site/index.html скриптом build-ru.py при деплое.
# bundle.sh читает VERSION сам.
# Использование: scripts/bump-version.sh 0.2.0
set -euo pipefail
cd "$(dirname "$0")/.."

NEW="${1:-}"
[ -n "$NEW" ] || { echo "Использование: $0 <version>  (напр. 0.2.0)"; exit 1; }
echo "$NEW" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Версия должна быть semver X.Y.Z"; exit 1; }

OLD="$(tr -d ' \n' < VERSION)"
[ "$OLD" != "$NEW" ] || { echo "Версия уже $NEW"; exit 0; }

# точная замена 'v<OLD>' → 'v<NEW>' на сайте (формат на сайте: vX.Y.Z, инвариант)
sed -i '' "s/v${OLD}/v${NEW}/g" site/index.html site/install.html site/ru/install.html
echo "$NEW" > VERSION

echo "✔ VERSION: $OLD → $NEW (сайт синхронизирован: index, install, ru/install; bundle.sh подхватит из VERSION)"
echo "  Дальше: добавь запись в CHANGELOG.md, пересобери (app/scripts/dmg.sh), задеплой сайт."

#!/bin/bash
# Собрать ad-hoc тестовый Zwitch.dmg и выложить на Cloudflare Pages (для внутреннего теста).
# ad-hoc подпись (не нотаризовано): у тестера будет «не удаётся проверить разработчика» → right-click Open.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "▸ сборка ad-hoc .dmg"
( cd app && SIGN_IDENTITY="-" ./scripts/dmg.sh )

echo "▸ копирую в site/"
cp app/build/Zwitch.dmg site/Zwitch.dmg

echo "▸ деплой на Cloudflare Pages"
./scripts/deploy-site.sh

echo "✔ тестовый билд: https://zwitch.pages.dev/Zwitch.dmg"
echo "  Тестеру: right-click → Open (Gatekeeper), затем Accessibility + «Проверить и включить»."

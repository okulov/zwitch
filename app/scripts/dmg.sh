#!/bin/bash
# Собирает Zwitch.dmg для раздачи: bundle.sh → .app → .dmg с симлинком на /Applications.
# Нотаризация (Developer ID) — отдельный шаг, требует Apple Developer аккаунта.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Zwitch"
APP="build/${APP_NAME}.app"
DMG="build/${APP_NAME}.dmg"
STAGE="build/dmg-stage"

./scripts/bundle.sh

echo "▸ готовлю содержимое .dmg"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/${APP_NAME}.app"
ln -s /Applications "$STAGE/Applications"

echo "▸ hdiutil create"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

echo "✔ готово: ${DMG}"
echo "  Без нотаризации Gatekeeper покажет предупреждение (right-click → Open в обход)."
echo "  Для чистой раздачи нужен Developer ID + notarytool (см. ниже)."
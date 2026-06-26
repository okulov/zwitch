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
echo "✔ собран: ${DMG}"

# Нотаризация: если есть Developer ID и сохранён notary-профиль — submit + staple.
NOTARY_PROFILE="${NOTARY_PROFILE:-zwitch-notary}"
if security find-identity -p codesigning -v 2>/dev/null | grep -q "Developer ID Application" \
   && xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  echo "▸ нотаризация (notarytool submit --wait, профиль '${NOTARY_PROFILE}')…"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  echo "▸ stapler staple"
  xcrun stapler staple "$DMG"
  echo "▸ проверка Gatekeeper"
  spctl --assess --type open --context context:primary-signature -v "$DMG" || true
  echo "✔ нотаризовано: ${DMG}"
else
  echo "⚠ нет Developer ID или notary-профиля '${NOTARY_PROFILE}' — собран НЕ нотаризованный .dmg."
  echo "  Gatekeeper покажет предупреждение (right-click → Open). Настрой Developer ID + "
  echo "  'xcrun notarytool store-credentials \"${NOTARY_PROFILE}\" ...' и пересобери."
fi
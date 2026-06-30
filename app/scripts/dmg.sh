#!/bin/bash
# Собирает Zwitch.dmg для раздачи: bundle.sh → .app → .dmg с симлинком на /Applications.
# Нотаризация (Developer ID) — отдельный шаг, требует Apple Developer аккаунта.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Zwitch"
APP="build/${APP_NAME}.app"
DMG="build/${APP_NAME}.dmg"
STAGE="build/dmg-stage"
BG="Resources/dmg-bg.png"

./scripts/bundle.sh

rm -f "$DMG"
DMGBUILD="$(command -v dmgbuild 2>/dev/null || echo "$HOME/.local/bin/dmgbuild")"
if [ -x "$DMGBUILD" ] && [ -f "$BG" ]; then
  # Оформленное окно: фон со стрелкой «Zwitch → Applications» + раскладка иконок.
  # dmgbuild пишет layout напрямую в .DS_Store — без Finder/AppleScript и TCC-промптов.
  echo "▸ dmgbuild (оформленное окно)"
  "$DMGBUILD" -s scripts/dmg-settings.py -D app="$APP" -D bg="$BG" "$APP_NAME" "$DMG"
  echo "✔ собран (styled): ${DMG}"
else
  # Фолбэк: простое окно без оформления.
  echo "⚠ нет dmgbuild или $BG — собираю простой .dmg (без оформления)"
  rm -rf "$STAGE"
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/${APP_NAME}.app"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
  rm -rf "$STAGE"
  echo "✔ собран (plain): ${DMG}"
fi

# Нотаризация: если есть Developer ID и сохранён notary-профиль — подпись DMG + submit + staple.
NOTARY_PROFILE="${NOTARY_PROFILE:-zwitch-notary}"
if security find-identity -p codesigning -v 2>/dev/null | grep -q "Developer ID Application" \
   && xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  # Apple рекомендует подписывать и сам контейнер (.dmg = disk image) Developer ID Application.
  DEVID=$(security find-identity -p codesigning -v 2>/dev/null | grep "Developer ID Application" | head -1 | sed -E 's/^[ ]*[0-9]+\) [0-9A-F]+ "(.*)"$/\1/')
  echo "▸ подпись DMG ('${DEVID}')"
  codesign --force --timestamp --sign "$DEVID" "$DMG"
  echo "▸ нотаризация (notarytool submit --wait, профиль '${NOTARY_PROFILE}')…"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  echo "▸ stapler staple"
  xcrun stapler staple "$DMG"
  echo "▸ проверка: stapler + Gatekeeper + подпись (БЛОКИРУЮЩАЯ)"
  ok=1
  xcrun stapler validate "$DMG" || ok=0
  spctl --assess --type open --context context:primary-signature -vv "$DMG" || ok=0
  codesign -vvv --deep --strict "$DMG" || ok=0
  if [ "$ok" != 1 ]; then
    echo "✗ ВЕРИФИКАЦИЯ НЕ ПРОЙДЕНА — артефакт НЕ публиковать. Разбери лог выше."
    exit 1
  fi
  echo "✔ нотаризовано и проверено: ${DMG}"
else
  echo "⚠ нет Developer ID или notary-профиля '${NOTARY_PROFILE}' — собран НЕ нотаризованный .dmg."
  echo "  Gatekeeper заблокирует (macOS 15+: System Settings → Privacy & Security → Open Anyway)."
  echo "  Настройка Developer ID + нотаризации — см. docs/RELEASE.md."
fi
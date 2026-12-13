#!/bin/bash
# Builds Zwitch.dmg for distribution: bundle.sh → .app → .dmg with a symlink to /Applications.
# Notarization (Developer ID) is a separate step and requires an Apple Developer account.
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
  # Styled window: background with a "Zwitch → Applications" arrow + icon layout.
  # dmgbuild writes the layout directly into .DS_Store - no Finder/AppleScript and no TCC prompts.
  echo "▸ dmgbuild (styled window)"
  "$DMGBUILD" -s scripts/dmg-settings.py -D app="$APP" -D bg="$BG" "$APP_NAME" "$DMG"
  echo "✔ built (styled): ${DMG}"
else
  # Fallback: a plain window without styling.
  echo "⚠ no dmgbuild or $BG - building a plain .dmg (unstyled)"
  rm -rf "$STAGE"
  mkdir -p "$STAGE"
  cp -R "$APP" "$STAGE/${APP_NAME}.app"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
  rm -rf "$STAGE"
  echo "✔ built (plain): ${DMG}"
fi

# Notarization: if a Developer ID and a saved notary profile exist - sign the DMG + submit + staple.
NOTARY_PROFILE="${NOTARY_PROFILE:-zwitch-notary}"
if security find-identity -p codesigning -v 2>/dev/null | grep -q "Developer ID Application" \
   && xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  # Apple recommends signing the container (.dmg = disk image) with Developer ID Application as well.
  DEVID=$(security find-identity -p codesigning -v 2>/dev/null | grep "Developer ID Application" | head -1 | sed -E 's/^[ ]*[0-9]+\) [0-9A-F]+ "(.*)"$/\1/')
  echo "▸ signing DMG ('${DEVID}')"
  codesign --force --timestamp --sign "$DEVID" "$DMG"
  echo "▸ notarization (notarytool submit --wait, profile '${NOTARY_PROFILE}')…"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  echo "▸ stapler staple"
  xcrun stapler staple "$DMG"
  echo "▸ verification: stapler + Gatekeeper + signature (BLOCKING)"
  ok=1
  xcrun stapler validate "$DMG" || ok=0
  spctl --assess --type open --context context:primary-signature -vv "$DMG" || ok=0
  codesign -vvv --deep --strict "$DMG" || ok=0
  if [ "$ok" != 1 ]; then
    echo "✗ VERIFICATION FAILED - do NOT publish the artifact. Check the log above."
    exit 1
  fi
  echo "✔ notarized and verified: ${DMG}"
else
  echo "⚠ no Developer ID or notary profile '${NOTARY_PROFILE}' - built a NON-notarized .dmg."
  echo "  Gatekeeper will block it (macOS 15+: System Settings → Privacy & Security → Open Anyway)."
  echo "  Notarization needs a Developer ID Application identity and a notarytool keychain profile (created with: xcrun notarytool store-credentials)."
fi
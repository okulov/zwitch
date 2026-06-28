#!/bin/bash
# Собирает Zwitch.app из SwiftPM executable (без Xcode).
# TCC-права (Accessibility / Input Monitoring) привязаны к bundle id + подписи,
# поэтому тестировать перехват нужно именно на этом бандле, НЕ на `swift run`.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Zwitch"
BUNDLE_ID="com.okulov.zwitch"
EXEC="LangSwitch"                 # имя SwiftPM executable-таргета (продукт = Zwitch)
OUT="build/${APP_NAME}.app"

# Единый источник версии — файл VERSION в корне репо. Не хардкодить версию здесь и на сайте.
VERSION="$(tr -d ' \n' < ../VERSION 2>/dev/null || echo 0.0.0)"

echo "▸ swift build -c release"
swift build -c release

BIN="$(swift build -c release --show-bin-path)/${EXEC}"
[ -f "$BIN" ] || { echo "Бинарь не найден: $BIN"; exit 1; }

echo "▸ собираю ${OUT}"
rm -rf "$OUT"
mkdir -p "${OUT}/Contents/MacOS" "${OUT}/Contents/Resources"
cp "$BIN" "${OUT}/Contents/MacOS/${APP_NAME}"

# иконка приложения
if [ -f Resources/Zwitch.icns ]; then
  cp Resources/Zwitch.icns "${OUT}/Contents/Resources/Zwitch.icns"
fi

cat > "${OUT}/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>     <string>${APP_NAME}</string>
    <key>CFBundleExecutable</key>      <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>      <string>${BUNDLE_ID}</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleIconFile</key>        <string>Zwitch</string>
    <key>CFBundleShortVersionString</key> <string>${VERSION}</string>
    <key>CFBundleVersion</key>         <string>${VERSION}</string>
    <key>LSMinimumSystemVersion</key>  <string>14.0</string>
    <key>LSUIElement</key>             <true/>
    <key>NSHumanReadableCopyright</key> <string>Zwitch</string>
</dict>
</plist>
PLIST

# Стабильная подпись важна для TCC: ad-hoc даёт designated requirement = cdhash,
# который меняется на КАЖДОЙ пересборке → права Input Monitoring/Accessibility слетают.
# Создай разово self-signed Code Signing cert в Keychain Access (Certificate Assistant →
# Create a Certificate → "Zwitch Dev", type: Code Signing) и запускай:
#   SIGN_IDENTITY="Zwitch Dev" ./scripts/bundle.sh
# Выбор identity: Developer ID (для нотаризации/раздачи) > Zwitch Dev (стабильная dev,
# TCC-гранты не слетают) > ad-hoc. Для Developer ID добавляем hardened runtime + timestamp.
HARDENED=""
if [ -z "${SIGN_IDENTITY:-}" ]; then
  if security find-identity -p codesigning -v 2>/dev/null | grep -q "Developer ID Application"; then
    SIGN_IDENTITY=$(security find-identity -p codesigning -v 2>/dev/null | grep "Developer ID Application" | head -1 | sed -E 's/^[ ]*[0-9]+\) [0-9A-F]+ "(.*)"$/\1/')
    HARDENED="--options runtime --timestamp"
  elif security find-identity -p codesigning 2>/dev/null | grep -q "Zwitch Dev"; then
    SIGN_IDENTITY="Zwitch Dev"
  else
    SIGN_IDENTITY="-"
  fi
fi
echo "▸ подпись identity='${SIGN_IDENTITY}' ${HARDENED}"
codesign --force --deep --sign "$SIGN_IDENTITY" $HARDENED "$OUT"

if [ "$SIGN_IDENTITY" = "-" ]; then
  echo "⚠ ad-hoc подпись: TCC-гранты (Accessibility/Input Monitoring) СЛЕТЯТ при следующей"
  echo "  пересборке. Для нормальной итерации задай стабильную identity:"
  echo "    SIGN_IDENTITY=\"Zwitch Dev\" ./scripts/bundle.sh"
fi
echo "✔ готово: ${OUT}"
echo "  designated requirement:"; codesign -d -r- "$OUT" 2>&1 | sed 's/^/    /'
echo "  Перенеси в /Applications, открой, выдай Accessibility + Input Monitoring."

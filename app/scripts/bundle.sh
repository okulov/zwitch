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

echo "▸ swift build -c release"
swift build -c release

BIN="$(swift build -c release --show-bin-path)/${EXEC}"
[ -f "$BIN" ] || { echo "Бинарь не найден: $BIN"; exit 1; }

echo "▸ собираю ${OUT}"
rm -rf "$OUT"
mkdir -p "${OUT}/Contents/MacOS" "${OUT}/Contents/Resources"
cp "$BIN" "${OUT}/Contents/MacOS/${APP_NAME}"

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
    <key>CFBundleShortVersionString</key> <string>0.1.0</string>
    <key>CFBundleVersion</key>         <string>1</string>
    <key>LSMinimumSystemVersion</key>  <string>13.0</string>
    <key>LSUIElement</key>             <true/>
    <key>NSHumanReadableCopyright</key> <string>Zwitch</string>
</dict>
</plist>
PLIST

echo "▸ ad-hoc подпись (для notarization позже — Developer ID)"
codesign --force --deep --sign - "$OUT"

echo "✔ готово: ${OUT}"
echo "  Перенеси в /Applications, открой, выдай Accessibility + Input Monitoring,"
echo "  затем тестируй перехват (TCC привязан к подписанному бандлу)."

#!/bin/bash
# Собирает Zwitch.app из SwiftPM executable (без Xcode).
# TCC-права (Accessibility / Input Monitoring) привязаны к bundle id + подписи,
# поэтому тестировать перехват нужно именно на этом бандле, НЕ на `swift run`.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Zwitch"
BUNDLE_ID="com.okulov.zwitch"
EXEC="Zwitch"                 # имя SwiftPM executable-таргета (продукт = Zwitch)
OUT="build/${APP_NAME}.app"

# Единый источник версии — файл VERSION в корне репо. Не хардкодить версию здесь и на сайте.
# VERSION_OVERRIDE нужен для живого теста обновления (собрать «старую» версию без правки VERSION).
VERSION="${VERSION_OVERRIDE:-$(tr -d ' \n' < ../VERSION 2>/dev/null || echo 0.0.0)}"

# Sparkle: адрес ленты (переопределяется для локального теста) и публичный EdDSA-ключ
# (публичный, лежит в репо; приватный живёт только в keychain владельца).
SU_FEED_RELEASE="https://getzwitch.app/appcast.xml"
SU_FEED_URL="${SU_FEED_URL:-$SU_FEED_RELEASE}"
SU_KEY_FILE="Resources/SUPublicEDKey"
SU_PUBLIC_KEY="$(tr -d ' \r\n' < "$SU_KEY_FILE" 2>/dev/null || true)"
[ -n "$SU_PUBLIC_KEY" ] || { echo "✘ нет публичного ключа Sparkle: ${SU_KEY_FILE} отсутствует или пуст (generate_keys из поставки Sparkle)"; exit 1; }

# Архитектуры сборки (через пробел). По умолчанию universal: сайт обещает Apple Silicon и Intel.
# Для быстрой локальной итерации: ARCHS="$(uname -m)" (так делает run-local.sh).
ARCHS="${ARCHS:-arm64 x86_64}"
ARCH_ARGS=()
for a in $ARCHS; do ARCH_ARGS+=(--arch "$a"); done

echo "▸ swift build -c release (${ARCHS})"
swift build -c release "${ARCH_ARGS[@]}"

# Каталог продуктов считаем один раз и с теми же аргументами: путь зависит от набора --arch.
BIN_DIR="$(swift build -c release "${ARCH_ARGS[@]}" --show-bin-path)"
BIN="${BIN_DIR}/${EXEC}"
[ -f "$BIN" ] || { echo "Бинарь не найден: $BIN"; exit 1; }

echo "▸ собираю ${OUT}"
rm -rf "$OUT"
mkdir -p "${OUT}/Contents/MacOS" "${OUT}/Contents/Resources" "${OUT}/Contents/Frameworks"
cp "$BIN" "${OUT}/Contents/MacOS/${APP_NAME}"

# Гвард: в бинаре должны быть все запрошенные архитектуры (иначе на Intel-маке не запустится).
HAVE_ARCHS="$(lipo -archs "${OUT}/Contents/MacOS/${APP_NAME}")"
for a in $ARCHS; do
  case " $HAVE_ARCHS " in
    *" $a "*) ;;
    *) echo "✘ в ${OUT}/Contents/MacOS/${APP_NAME} нет архитектуры ${a} (есть: ${HAVE_ARCHS})"; exit 1 ;;
  esac
done

# Sparkle.framework: из bin-path сборки, иначе из артефакта SPM.
SPARKLE_SRC="${BIN_DIR}/Sparkle.framework"
if [ ! -d "$SPARKLE_SRC" ]; then
  SPARKLE_SRC="$(ls -d .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-*/Sparkle.framework 2>/dev/null | head -1)"
fi
[ -d "${SPARKLE_SRC:-}" ] || { echo "✘ Sparkle.framework не найден"; exit 1; }
ditto "$SPARKLE_SRC" "${OUT}/Contents/Frameworks/Sparkle.framework"
# XPC-сервисы нужны только песочнице (sparkle-project.org/documentation/sandboxing);
# Zwitch не в песочнице (системный перехват клавиш), поэтому выкидываем.
rm -rf "${OUT}/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" \
       "${OUT}/Contents/Frameworks/Sparkle.framework/XPCServices"

# Бинарь ищет фреймворк через @rpath: добавить rpath, если SwiftPM его не прописал.
if ! otool -l "${OUT}/Contents/MacOS/${APP_NAME}" | grep -q "@executable_path/../Frameworks"; then
  install_name_tool -add_rpath "@executable_path/../Frameworks" "${OUT}/Contents/MacOS/${APP_NAME}"
fi

# иконка приложения
if [ -f Resources/Zwitch.icns ]; then
  cp Resources/Zwitch.icns "${OUT}/Contents/Resources/Zwitch.icns"
fi

# Политика обновлений Sparkle (её применяет к СЛЕДУЮЩЕМУ обновлению каждая установленная копия):
# - SURequireSignedFeed: лента обязана быть подписана EdDSA (sign_update встраивает подпись в
#   appcast.xml), иначе Sparkle её отвергает. Без ключа подпись ленты не проверяется вообще.
# - SUVerifyUpdateBeforeExtraction: подпись DMG проверяется ДО монтирования. Sparkle требует
#   его вместе с SURequireSignedFeed, иначе апдейтер не стартует (SPUUpdater.m).
# - SUAllowsAutomaticUpdates=false: только мягкие напоминания, окно Sparkle не предлагает
#   «ставить автоматически» (тихая установка без бейджа).
#
# Локальная тестовая лента (http://127.0.0.1 / localhost): с macOS 14 ATS по умолчанию не пускает
# на IP-адреса, Sparkle не скачает ни ленту, ни DMG. Исключение NSAllowsLocalNetworking ставится
# ТОЛЬКО для такой ленты; сборка с релизной лентой его не получает никогда.
ATS_LOCAL=""
if [ "$SU_FEED_URL" != "$SU_FEED_RELEASE" ]; then
  echo "⚠ НЕ релизная лента: ${SU_FEED_URL} - такую сборку не раздавать"
  case "$SU_FEED_URL" in
    http://127.0.0.1:*|http://127.0.0.1/*|http://localhost:*|http://localhost/*)
      ATS_LOCAL='<key>NSAppTransportSecurity</key>
    <dict><key>NSAllowsLocalNetworking</key><true/></dict>'
      echo "⚠ тестовая сборка: ATS пускает в локальную сеть (NSAllowsLocalNetworking)"
      ;;
  esac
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
    <key>SUFeedURL</key>               <string>${SU_FEED_URL}</string>
    <key>SUPublicEDKey</key>           <string>${SU_PUBLIC_KEY}</string>
    <key>SUEnableAutomaticChecks</key> <true/>
    <key>SUScheduledCheckInterval</key> <integer>86400</integer>
    <key>SURequireSignedFeed</key>     <true/>
    <key>SUVerifyUpdateBeforeExtraction</key> <true/>
    <key>SUAllowsAutomaticUpdates</key> <false/>
    ${ATS_LOCAL}
    <key>CFBundleLocalizations</key>
    <array><string>en</string><string>ru</string></array>
</dict>
</plist>
PLIST

# Info.plist собран подстановкой переменных (SU_FEED_URL, ключ) без XML-экранирования:
# невалидный plist ломает запуск, поэтому проверяем до подписи.
if ! LINT="$(plutil -lint "${OUT}/Contents/Info.plist" 2>&1)"; then
  echo "✘ Info.plist невалиден - проверь SU_FEED_URL и SUPublicEDKey на спецсимволы XML (& < >):"
  echo "  ${LINT}"
  exit 1
fi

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
# Изнутри наружу, без --deep (он перетирает подписи вложенного кода и ломает нотаризацию).
# Тот же identity для всех слоёв → designated requirement приложения не меняется,
# TCC-гранты переживают обновление.
SPK="${OUT}/Contents/Frameworks/Sparkle.framework"
for part in "${SPK}/Versions/B/Autoupdate" "${SPK}/Versions/B/Updater.app" "$SPK"; do
  codesign --force --sign "$SIGN_IDENTITY" $HARDENED "$part"
done
codesign --force --sign "$SIGN_IDENTITY" $HARDENED "$OUT"

if [ "$SIGN_IDENTITY" = "-" ]; then
  echo "⚠ ad-hoc подпись: TCC-гранты (Accessibility/Input Monitoring) СЛЕТЯТ при следующей"
  echo "  пересборке. Для нормальной итерации задай стабильную identity:"
  echo "    SIGN_IDENTITY=\"Zwitch Dev\" ./scripts/bundle.sh"
fi
echo "✔ готово: ${OUT}"
echo "  designated requirement:"; codesign -d -r- "$OUT" 2>&1 | sed 's/^/    /'
echo "  Перенеси в /Applications, открой, выдай Accessibility + Input Monitoring."

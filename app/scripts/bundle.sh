#!/bin/bash
# Builds Zwitch.app from a SwiftPM executable (without Xcode).
# TCC permissions (Accessibility / Input Monitoring) are bound to the bundle id + signature,
# so interception must be tested on this bundle, NOT on `swift run`.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Zwitch"
BUNDLE_ID="com.okulov.zwitch"
EXEC="Zwitch"                 # name of the SwiftPM executable target (product = Zwitch)
OUT="build/${APP_NAME}.app"

# Single source of the version is the VERSION file at the repo root. Do not hardcode the version here or on the site.
# VERSION_OVERRIDE is for live update testing (build an "old" version without editing VERSION).
VERSION="${VERSION_OVERRIDE:-$(tr -d ' \n' < ../VERSION 2>/dev/null || echo 0.0.0)}"

# Sparkle: feed URL (overridable for local testing) and the public EdDSA key
# (public, kept in the repo; the private one lives only in the owner's keychain).
SU_FEED_RELEASE="https://getzwitch.app/appcast.xml"
SU_FEED_URL="${SU_FEED_URL:-$SU_FEED_RELEASE}"
SU_KEY_FILE="Resources/SUPublicEDKey"
SU_PUBLIC_KEY="$(tr -d ' \r\n' < "$SU_KEY_FILE" 2>/dev/null || true)"
[ -n "$SU_PUBLIC_KEY" ] || { echo "✘ no Sparkle public key: ${SU_KEY_FILE} is missing or empty (generate_keys from the Sparkle distribution)"; exit 1; }

# Build architectures (space-separated). Universal by default: the site promises Apple Silicon and Intel.
# For fast local iteration: ARCHS="$(uname -m)" (run-local.sh does this).
ARCHS="${ARCHS:-arm64 x86_64}"
ARCH_ARGS=()
for a in $ARCHS; do ARCH_ARGS+=(--arch "$a"); done

echo "▸ swift build -c release (${ARCHS})"
swift build -c release "${ARCH_ARGS[@]}"

# Compute the products directory once and with the same arguments: the path depends on the --arch set.
BIN_DIR="$(swift build -c release "${ARCH_ARGS[@]}" --show-bin-path)"
BIN="${BIN_DIR}/${EXEC}"
[ -f "$BIN" ] || { echo "Binary not found: $BIN"; exit 1; }

echo "▸ building ${OUT}"
rm -rf "$OUT"
mkdir -p "${OUT}/Contents/MacOS" "${OUT}/Contents/Resources" "${OUT}/Contents/Frameworks"
cp "$BIN" "${OUT}/Contents/MacOS/${APP_NAME}"

# Guard: the binary must contain all requested architectures (otherwise it will not launch on an Intel Mac).
HAVE_ARCHS="$(lipo -archs "${OUT}/Contents/MacOS/${APP_NAME}")"
for a in $ARCHS; do
  case " $HAVE_ARCHS " in
    *" $a "*) ;;
    *) echo "✘ ${OUT}/Contents/MacOS/${APP_NAME} lacks architecture ${a} (has: ${HAVE_ARCHS})"; exit 1 ;;
  esac
done

# Sparkle.framework: from the build bin-path, otherwise from the SPM artifact.
SPARKLE_SRC="${BIN_DIR}/Sparkle.framework"
if [ ! -d "$SPARKLE_SRC" ]; then
  SPARKLE_SRC="$(ls -d .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-*/Sparkle.framework 2>/dev/null | head -1)"
fi
[ -d "${SPARKLE_SRC:-}" ] || { echo "✘ Sparkle.framework not found"; exit 1; }
ditto "$SPARKLE_SRC" "${OUT}/Contents/Frameworks/Sparkle.framework"
# XPC services are only needed by the sandbox (sparkle-project.org/documentation/sandboxing);
# Zwitch is not sandboxed (system-wide key interception), so we drop them.
rm -rf "${OUT}/Contents/Frameworks/Sparkle.framework/Versions/B/XPCServices" \
       "${OUT}/Contents/Frameworks/Sparkle.framework/XPCServices"

# The binary finds the framework via @rpath: add an rpath if SwiftPM did not set it.
if ! otool -l "${OUT}/Contents/MacOS/${APP_NAME}" | grep -q "@executable_path/../Frameworks"; then
  install_name_tool -add_rpath "@executable_path/../Frameworks" "${OUT}/Contents/MacOS/${APP_NAME}"
fi

# app icon
if [ -f Resources/Zwitch.icns ]; then
  cp Resources/Zwitch.icns "${OUT}/Contents/Resources/Zwitch.icns"
fi

# Sparkle update policy (applied to the NEXT update by every installed copy):
# - SURequireSignedFeed: the feed must be EdDSA-signed (sign_update embeds the signature in
#   appcast.xml), otherwise Sparkle rejects it. Without the key the feed signature is not checked at all.
# - SUVerifyUpdateBeforeExtraction: the DMG signature is checked BEFORE mounting. Sparkle requires
#   it together with SURequireSignedFeed, otherwise the updater does not start (SPUUpdater.m).
# - SUAllowsAutomaticUpdates=false: gentle reminders only, the Sparkle window does not offer
#   "install automatically" (silent install without a badge).
#
# Local test feed (http://127.0.0.1 / localhost): since macOS 14 ATS by default does not allow
# IP addresses, so Sparkle would download neither the feed nor the DMG. The NSAllowsLocalNetworking exception is set
# ONLY for such a feed; a build with the release feed never gets it.
ATS_LOCAL=""
if [ "$SU_FEED_URL" != "$SU_FEED_RELEASE" ]; then
  echo "⚠ NOT the release feed: ${SU_FEED_URL} - do not distribute such a build"
  case "$SU_FEED_URL" in
    http://127.0.0.1:*|http://127.0.0.1/*|http://localhost:*|http://localhost/*)
      ATS_LOCAL='<key>NSAppTransportSecurity</key>
    <dict><key>NSAllowsLocalNetworking</key><true/></dict>'
      echo "⚠ test build: ATS allows the local network (NSAllowsLocalNetworking)"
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

# The Info.plist is assembled by variable substitution (SU_FEED_URL, key) without XML escaping:
# an invalid plist breaks launch, so we check before signing.
if ! LINT="$(plutil -lint "${OUT}/Contents/Info.plist" 2>&1)"; then
  echo "✘ Info.plist is invalid - check SU_FEED_URL and SUPublicEDKey for XML special characters (& < >):"
  echo "  ${LINT}"
  exit 1
fi

# A stable signature matters for TCC: ad-hoc gives designated requirement = cdhash,
# which changes on EVERY rebuild → Input Monitoring/Accessibility permissions are lost.
# Create a self-signed Code Signing cert once in Keychain Access (Certificate Assistant →
# Create a Certificate → "Zwitch Dev", type: Code Signing) and run:
#   SIGN_IDENTITY="Zwitch Dev" ./scripts/bundle.sh
# Identity choice: Developer ID (for notarization/distribution) > Zwitch Dev (stable dev,
# TCC grants persist) > ad-hoc. For Developer ID we add hardened runtime + timestamp.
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
echo "▸ signing identity='${SIGN_IDENTITY}' ${HARDENED}"
# Inside out, without --deep (it overwrites signatures of nested code and breaks notarization).
# The same identity for all layers → the app's designated requirement does not change,
# TCC grants survive an update.
SPK="${OUT}/Contents/Frameworks/Sparkle.framework"
for part in "${SPK}/Versions/B/Autoupdate" "${SPK}/Versions/B/Updater.app" "$SPK"; do
  codesign --force --sign "$SIGN_IDENTITY" $HARDENED "$part"
done
codesign --force --sign "$SIGN_IDENTITY" $HARDENED "$OUT"

if [ "$SIGN_IDENTITY" = "-" ]; then
  echo "⚠ ad-hoc signature: TCC grants (Accessibility/Input Monitoring) will be LOST on the next"
  echo "  rebuild. For normal iteration set up a stable identity:"
  echo "    SIGN_IDENTITY=\"Zwitch Dev\" ./scripts/bundle.sh"
fi
echo "✔ done: ${OUT}"
echo "  designated requirement:"; codesign -d -r- "$OUT" 2>&1 | sed 's/^/    /'
echo "  Move it to /Applications, open it, grant Accessibility + Input Monitoring."

#!/bin/bash
# Build an AD-HOC (NOT notarized) Zwitch.dmg and publish it to PROD getzwitch.app.
# deploy-site.sh deploys the 'zwitch' project / main branch by default - that is the public site.
# Once notarization works, use the notarized path (app/scripts/dmg.sh +
# scripts/deploy-site.sh), NOT this script.
set -euo pipefail
cd "$(dirname "$0")/.."

# Protection against accidentally publishing ad-hoc to prod (especially when a Developer ID already exists).
if security find-identity -p codesigning -v 2>/dev/null | grep -q "Developer ID Application"; then
  echo "⚠ A Developer ID is in the keychain - this script will still build AD-HOC and overwrite the prod DMG."
fi
if [ "${CONFIRM:-}" != "1" ]; then
  read -r -p "Publish the AD-HOC DMG to PROD getzwitch.app (overwrites the current one)? [y/N] " ans
  case "$ans" in y|Y) ;; *) echo "Cancelled. (For a non-interactive run: CONFIRM=1)"; exit 1;; esac
fi

echo "▸ building ad-hoc .dmg"
( cd app && SIGN_IDENTITY="-" ./scripts/dmg.sh )

echo "▸ copying to site/"
cp app/build/Zwitch.dmg site/Zwitch.dmg

echo "▸ deploying to Cloudflare Pages"
./scripts/deploy-site.sh

echo "✔ published (ad-hoc): https://getzwitch.app/Zwitch.dmg"
echo "  For the user (macOS 15+/26): System Settings → Privacy & Security → Open Anyway, then Accessibility."

#!/bin/bash
# Local iteration: build with the stable "Zwitch Dev" signature, install into /Applications,
# restart. A stable designated requirement → TCC grants (Accessibility) are NOT lost
# between builds: grant once, then just rebuild with this script.
set -euo pipefail
cd "$(dirname "$0")/.."   # → app/

APP="/Applications/Zwitch.app"

echo "▸ closing the running instance"
pkill -f "Zwitch.app/Contents/MacOS/Zwitch" 2>/dev/null || true
sleep 0.3

# bundle.sh will pick "Zwitch Dev" itself if there is no Developer ID.
# Native architecture only: a local build is faster, universal is only needed for a release (dmg.sh).
ARCHS="$(uname -m)" ./scripts/bundle.sh

echo "▸ installing to $APP"
rm -rf "$APP"
ditto build/Zwitch.app "$APP"

echo "▸ launching"
open "$APP"
echo "✔ done. Zwitch Dev signature → grants persist between rebuilds."
echo "  (The first time after moving from ad-hoc you need to grant Accessibility once more - stable after that.)"

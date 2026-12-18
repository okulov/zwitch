#!/bin/bash
# Single version bump. The source of truth is the VERSION file at the root.
# Updates VERSION and syncs the site (site/index.html, site/install.html, site/ru/install.html).
# site/ru/index.html is left alone: it is generated from site/index.html by build-ru.py at deploy time.
# bundle.sh reads VERSION itself.
# Usage: scripts/bump-version.sh 0.2.0
set -euo pipefail
cd "$(dirname "$0")/.."

NEW="${1:-}"
[ -n "$NEW" ] || { echo "Usage: $0 <version>  (e.g. 0.2.0)"; exit 1; }
echo "$NEW" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "Version must be semver X.Y.Z"; exit 1; }

OLD="$(tr -d ' \n' < VERSION)"
[ "$OLD" != "$NEW" ] || { echo "Version is already $NEW"; exit 0; }

# exact replacement of 'v<OLD>' → 'v<NEW>' on the site (format on the site: vX.Y.Z, invariant)
sed -i '' "s/v${OLD}/v${NEW}/g" site/index.html site/install.html site/ru/install.html
# JSON-LD uses a bare version string without the visible "v" prefix.
sed -i '' 's/"softwareVersion":"[^"]*"/"softwareVersion":"'"$NEW"'"/' site/index.html
echo "$NEW" > VERSION

echo "✔ VERSION: $OLD → $NEW (site synced: index, install, ru/install; bundle.sh will pick it up from VERSION)"
echo "  Next: add an entry to CHANGELOG.md, rebuild (app/scripts/dmg.sh), deploy the site."

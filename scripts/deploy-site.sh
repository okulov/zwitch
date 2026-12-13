#!/bin/bash
# Deploy the landing page to Cloudflare Pages. Requires a filled .env (CLOUDFLARE_ACCOUNT_ID, CLOUDFLARE_API_TOKEN).
set -euo pipefail
cd "$(dirname "$0")/.."

# Guard before everything else: the feed is signed, the latest version's DMG and Zwitch.dmg are in place.
# Versioned DMGs are not in git; deploying without them would break updates for every installed copy.
python3 scripts/check-appcast.py || { echo "✘ deploy cancelled (see above)"; exit 1; }

[ -f .env ] || { echo "No .env - fill it in from .env.example"; exit 1; }
set -a; . ./.env; set +a
: "${CLOUDFLARE_ACCOUNT_ID:?fill in CLOUDFLARE_ACCOUNT_ID in .env}"
: "${CLOUDFLARE_API_TOKEN:?fill in CLOUDFLARE_API_TOKEN in .env}"

PROJECT="${1:-zwitch}"

# Regenerate the Russian version (/ru/) from index.html so EN and RU do not drift apart.
echo "▸ regenerating the RU version (site/ru/) from index.html"
python3 scripts/build-ru.py

# Pin the wrangler version (not @latest): otherwise, with CLOUDFLARE_API_TOKEN exported,
# a live-resolved package version would run - a supply-chain risk. Bump deliberately.
WRANGLER="wrangler@${WRANGLER_VERSION:-4.105.0}"

echo "▸ creating the Pages project '$PROJECT' (if it does not exist yet)… [$WRANGLER]"
npx -y "$WRANGLER" pages project create "$PROJECT" --production-branch=main 2>/dev/null || true

echo "▸ deploying ./site → Cloudflare Pages"
npx -y "$WRANGLER" pages deploy site --project-name="$PROJECT" --branch=main --commit-dirty=true

echo "✔ done. Preview URL above (*.pages.dev)."
echo "  Custom domain getzwitch.app: dash → Workers & Pages → $PROJECT → Custom domains →"
echo "  Set up a custom domain → getzwitch.app (DNS is added automatically, the domain is in the same account)."

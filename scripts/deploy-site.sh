#!/bin/bash
# Деплой лендинга на Cloudflare Pages. Требует заполненный .env (CLOUDFLARE_ACCOUNT_ID, CLOUDFLARE_API_TOKEN).
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f .env ] || { echo "Нет .env — заполни по .env.example"; exit 1; }
set -a; . ./.env; set +a
: "${CLOUDFLARE_ACCOUNT_ID:?заполни CLOUDFLARE_ACCOUNT_ID в .env}"
: "${CLOUDFLARE_API_TOKEN:?заполни CLOUDFLARE_API_TOKEN в .env}"

PROJECT="${1:-zwitch}"

echo "▸ создаю проект Pages '$PROJECT' (если ещё нет)…"
npx -y wrangler@latest pages project create "$PROJECT" --production-branch=main 2>/dev/null || true

echo "▸ деплою ./site → Cloudflare Pages"
npx -y wrangler@latest pages deploy site --project-name="$PROJECT" --branch=main --commit-dirty=true

echo "✔ готово. Превью-URL выше (*.pages.dev)."
echo "  Кастомный домен getzwitch.app: dash → Workers & Pages → $PROJECT → Custom domains →"
echo "  Set up a custom domain → getzwitch.app (DNS добавится автоматически, домен в этом же аккаунте)."

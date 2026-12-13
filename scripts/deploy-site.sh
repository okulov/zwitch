#!/bin/bash
# Деплой лендинга на Cloudflare Pages. Требует заполненный .env (CLOUDFLARE_ACCOUNT_ID, CLOUDFLARE_API_TOKEN).
set -euo pipefail
cd "$(dirname "$0")/.."

# Гард до всего остального: лента подписана, DMG последней версии и Zwitch.dmg на месте.
# Версионные DMG не в git, деплой без них сломал бы обновление у всех установленных копий.
python3 scripts/check-appcast.py || { echo "✘ деплой отменён (см. выше)"; exit 1; }

[ -f .env ] || { echo "Нет .env — заполни по .env.example"; exit 1; }
set -a; . ./.env; set +a
: "${CLOUDFLARE_ACCOUNT_ID:?заполни CLOUDFLARE_ACCOUNT_ID в .env}"
: "${CLOUDFLARE_API_TOKEN:?заполни CLOUDFLARE_API_TOKEN в .env}"

PROJECT="${1:-zwitch}"

# Регенерируем русскую версию (/ru/) из index.html, чтобы EN и RU не разъезжались.
echo "▸ регенерирую RU-версию (site/ru/) из index.html"
python3 scripts/build-ru.py

# Пинуем версию wrangler (не @latest): иначе под экспортированным CLOUDFLARE_API_TOKEN
# выполнялась бы live-резолвленная версия пакета — supply-chain риск. Бампить осознанно.
WRANGLER="wrangler@${WRANGLER_VERSION:-4.105.0}"

echo "▸ создаю проект Pages '$PROJECT' (если ещё нет)… [$WRANGLER]"
npx -y "$WRANGLER" pages project create "$PROJECT" --production-branch=main 2>/dev/null || true

echo "▸ деплою ./site → Cloudflare Pages"
npx -y "$WRANGLER" pages deploy site --project-name="$PROJECT" --branch=main --commit-dirty=true

echo "✔ готово. Превью-URL выше (*.pages.dev)."
echo "  Кастомный домен getzwitch.app: dash → Workers & Pages → $PROJECT → Custom domains →"
echo "  Set up a custom domain → getzwitch.app (DNS добавится автоматически, домен в этом же аккаунте)."

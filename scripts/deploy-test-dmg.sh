#!/bin/bash
# Собрать AD-HOC (НЕ нотаризованный) Zwitch.dmg и опубликовать его на ПРОД getzwitch.app.
# deploy-site.sh по умолчанию деплоит проект 'zwitch' / ветку main — это публичный сайт.
# Когда заработает нотаризация — используй нотаризованный путь (app/scripts/dmg.sh +
# scripts/deploy-site.sh), а НЕ этот скрипт.
set -euo pipefail
cd "$(dirname "$0")/.."

# Защита от случайной публикации ad-hoc на прод (особенно когда уже есть Developer ID).
if security find-identity -p codesigning -v 2>/dev/null | grep -q "Developer ID Application"; then
  echo "⚠ В связке есть Developer ID — этот скрипт всё равно соберёт AD-HOC и перетрёт прод-DMG."
fi
if [ "${CONFIRM:-}" != "1" ]; then
  read -r -p "Опубликовать AD-HOC DMG на ПРОД getzwitch.app (перетрёт текущий)? [y/N] " ans
  case "$ans" in y|Y) ;; *) echo "Отменено. (Для неинтерактивного запуска: CONFIRM=1)"; exit 1;; esac
fi

echo "▸ сборка ad-hoc .dmg"
( cd app && SIGN_IDENTITY="-" ./scripts/dmg.sh )

echo "▸ копирую в site/"
cp app/build/Zwitch.dmg site/Zwitch.dmg

echo "▸ деплой на Cloudflare Pages"
./scripts/deploy-site.sh

echo "✔ опубликовано (ad-hoc): https://getzwitch.app/Zwitch.dmg"
echo "  Юзеру (macOS 15+/26): System Settings → Privacy & Security → «Open Anyway», затем Accessibility."

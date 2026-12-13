#!/bin/bash
# Локальная итерация: собрать со стабильной подписью «Zwitch Dev», поставить в /Applications,
# перезапустить. Стабильный designated requirement → TCC-гранты (Accessibility) НЕ слетают
# между сборками: разрешаешь один раз, дальше просто пересобираешь этим скриптом.
set -euo pipefail
cd "$(dirname "$0")/.."   # → app/

APP="/Applications/Zwitch.app"

echo "▸ закрываю запущенный экземпляр"
pkill -f "Zwitch.app/Contents/MacOS/Zwitch" 2>/dev/null || true
sleep 0.3

# bundle.sh сам выберет «Zwitch Dev», если нет Developer ID.
# Только нативная архитектура: локальная сборка быстрее, universal нужен лишь релизу (dmg.sh).
ARCHS="$(uname -m)" ./scripts/bundle.sh

echo "▸ ставлю в $APP"
rm -rf "$APP"
ditto build/Zwitch.app "$APP"

echo "▸ запускаю"
open "$APP"
echo "✔ готово. Подпись Zwitch Dev → гранты сохраняются между пересборками."
echo "  (Первый раз после перехода с ad-hoc нужно выдать Accessibility ещё раз — потом стабильно.)"

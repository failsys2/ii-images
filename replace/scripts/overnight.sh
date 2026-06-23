#!/usr/bin/env bash
# Ночной прогон replace: gen выключен, thermal между кадрами, лог в output/overnight.log
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export II_ROOT="$ROOT"
LOG="${ROOT}/output/overnight.log"

exec >>"$LOG" 2>&1
echo "=== overnight $(date) ==="

# gen не должен жрать CPU вместе с replace
if docker ps --format '{{.Names}}' | grep -q '^comfyui-gen-server$'; then
  echo "Останавливаем gen..."
  (cd "${ROOT}/../gen" && docker compose stop)
fi

# replace должен быть жив
if ! curl -sf http://127.0.0.1:8189/system_stats >/dev/null; then
  echo "Поднимаем replace..."
  (cd "$ROOT" && docker compose up -d)
  for _ in $(seq 1 40); do
    curl -sf http://127.0.0.1:8189/system_stats >/dev/null && break
    sleep 5
  done
fi

cd "$ROOT"
./scripts/check_models.sh
./batch_replace.sh prompts/test_portrait_bgs.txt --profile fast --resume
echo "=== overnight done $(date) ==="

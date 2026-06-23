#!/usr/bin/env bash
# Держит batch_replace живым до 4 PNG; thermal между кадрами; gen выключен
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export II_ROOT="$ROOT"
LOG="${ROOT}/output/overnight.log"
PAIRS="${ROOT}/prompts/test_portrait_bgs.txt"
NEED=4

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOG"; }

log "=== watch_overnight start ==="

# gen off
if docker ps --format '{{.Names}}' | grep -q '^comfyui-gen-server$'; then
  log "stop gen"
  (cd "${ROOT}/../gen" && docker compose stop)
fi

# replace up
if ! curl -sf http://127.0.0.1:8189/system_stats >/dev/null; then
  log "start replace"
  (cd "$ROOT" && docker compose up -d)
  for _ in $(seq 1 60); do
    curl -sf http://127.0.0.1:8189/system_stats >/dev/null && break
    sleep 5
  done
fi

count_done() {
  find "${ROOT}/output" -maxdepth 1 -name 'portrait_test_fast_*.png' 2>/dev/null | wc -l
}

while [[ "$(count_done)" -lt "$NEED" ]]; do
  n=$(count_done)
  running=$(curl -sf http://127.0.0.1:8189/queue 2>/dev/null | jq '.queue_running | length' || echo 0)
  temp=$(sensors -u 2>/dev/null | awk '/^k10temp/,/temp1_input/ {if(/temp1_input/) printf "%.0f", $2; exit}')
  log "done=$n/$NEED queue=$running temp=${temp:-?}C"

  if [[ "$running" -eq 0 ]]; then
    log "batch --resume"
    (cd "$ROOT" && ./batch_replace.sh "$PAIRS" --profile fast --resume) >>"$LOG" 2>&1 || true
    sleep 10
    [[ "$(count_done)" -ge "$NEED" ]] && break
  fi
  sleep 30
done

log "=== watch_overnight complete: $(count_done) png ==="

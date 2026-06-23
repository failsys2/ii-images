#!/usr/bin/env bash
# Ночной прогон: fast → balanced → quality, по 4 фона, thermal, gen выключен
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export II_ROOT="$ROOT"
LOG="${ROOT}/output/overnight_all.log"
PAIRS="${ROOT}/prompts/test_portrait_bgs.txt"
PROFILES=(fast balanced quality)
NEED=4

log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOG"; }

count_profile() {
    local p="$1"
    find "${ROOT}/output" -maxdepth 1 -name "portrait_test_${p}_*.png" 2>/dev/null | wc -l
}

log "=== overnight_all start ==="

if docker ps --format '{{.Names}}' | grep -q '^comfyui-gen-server$'; then
  log "stop gen"
  (cd "${ROOT}/../gen" && docker compose stop)
fi

if ! curl -sf http://127.0.0.1:8189/system_stats >/dev/null; then
  log "start replace"
  (cd "$ROOT" && docker compose up -d)
  for _ in $(seq 1 60); do
    curl -sf http://127.0.0.1:8189/system_stats >/dev/null && break
    sleep 5
  done
fi

for profile in "${PROFILES[@]}"; do
  log "=== profile $profile ==="
  while [[ "$(count_profile "$profile")" -lt "$NEED" ]]; do
    n=$(count_profile "$profile")
    running=$(curl -sf http://127.0.0.1:8189/queue 2>/dev/null | jq '.queue_running | length' || echo 0)
    temp=$(sensors -u 2>/dev/null | awk '/^k10temp-pci/ {c=1} c&&/temp1_input/ {printf "%.0f",$2; exit}')
    log "profile=$profile done=$n/$NEED queue=$running temp=${temp:-?}C"

    if [[ "$running" -eq 0 ]]; then
      log "batch --profile $profile --resume"
      (cd "$ROOT" && ./batch_replace.sh "$PAIRS" --profile "$profile" --resume) >>"$LOG" 2>&1 || true
      sleep 15
      [[ "$(count_profile "$profile")" -ge "$NEED" ]] && break
    fi
    sleep 30
  done
  log "profile $profile complete: $(count_profile "$profile")"
done

log "=== overnight_all done ==="
log "fast=$(count_profile fast) balanced=$(count_profile balanced) quality=$(count_profile quality)"

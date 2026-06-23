#!/usr/bin/env bash
# Ждёт 8 wallpaper PNG, затем переключает gen → replace и гоняет fast-тест
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GEN="${ROOT}/gen"
REP="${ROOT}/replace"
LOG="${REP}/output/wait_and_start.log"

mkdir -p "${REP}/output"
log() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*" | tee -a "$LOG"; }

log "=== wait_and_start ==="

wallpaper_count() {
    find "${GEN}/output" -maxdepth 1 -name '*wallpaper*.png' 2>/dev/null | wc -l
}

log "Ждём 8/8 wallpapers..."
while true; do
    n=$(wallpaper_count)
    running=$(curl -sf http://127.0.0.1:8188/queue 2>/dev/null | jq '.queue_running | length' 2>/dev/null || echo 1)
    log "wallpapers=$n queue_running=$running"
    if [[ "$n" -ge 8 && "$running" == "0" ]]; then
        break
    fi
    sleep 30
done

log "Wallpapers готовы. Переключаем на replace..."
cd "$GEN" && docker compose stop
cd "$REP" && docker compose up -d

log "Ждём ComfyUI :8189..."
for i in $(seq 1 40); do
    curl -sf http://127.0.0.1:8189/system_stats >/dev/null 2>&1 && break
    sleep 5
done

log "pip deps BiRefNet..."
docker exec comfyui-replace-server pip3 install -q numpy opencv-python-headless timm 2>/dev/null || \
docker exec comfyui-replace-server pip3 install -q numpy opencv-python timm

docker restart comfyui-replace-server
sleep 20

for i in $(seq 1 40); do
    curl -sf http://127.0.0.1:8189/system_stats >/dev/null 2>&1 && break
    sleep 5
done

cd "$REP"
./scripts/check_models.sh
log "Запуск batch fast test..."
./batch_replace.sh prompts/test_portrait_bgs.txt --profile fast
log "=== done ==="

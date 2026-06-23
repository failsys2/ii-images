#!/usr/bin/env bash
set -euo pipefail

CONTAINER="${COMFY_CONTAINER:-comfyui-gen-server}"

if ! docker ps --format '{{.Names}}' | grep -qx "$CONTAINER"; then
    echo "❌ Контейнер '$CONTAINER' не запущен. Сначала: docker compose up -d"
    exit 1
fi

docker exec "$CONTAINER" python3 /app/scripts/download_models.py

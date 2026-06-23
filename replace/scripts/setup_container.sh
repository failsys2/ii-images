#!/usr/bin/env bash
# Однократно после первого up replace-контейнера (или после пересборки образа)
set -euo pipefail
docker exec comfyui-replace-server pip3 install -q \
  'gguf>=0.13.0' sentencepiece protobuf opencv-python-headless timm
docker restart comfyui-replace-server
echo "Ждём :8189..."
for _ in $(seq 1 30); do
  curl -sf http://127.0.0.1:8189/system_stats >/dev/null && { echo OK; exit 0; }
  sleep 3
done
echo "❌ ComfyUI не поднялся"; exit 1

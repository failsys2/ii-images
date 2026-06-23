#!/usr/bin/env bash
# Первичная настройка с нуля (после git clone).
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

echo "▶ custom nodes"
"${ROOT}/scripts/setup_custom_nodes.sh"

echo "▶ образ ComfyUI (CPU)"
"${ROOT}/scripts/build_image.sh"

echo "▶ каталоги output/input"
mkdir -p gen/output replace/output replace/input models/{diffusion_models/FLUX1,vae,clip,loras,BiRefNet,birefnet}

if [[ ! -f models/BiRefNet/General.safetensors ]] && [[ -f models/birefnet/birefnet.safetensors ]]; then
  ln -sf ../birefnet/birefnet.safetensors models/BiRefNet/General.safetensors
fi

cat <<'EOF'

Дальше:
  1. cp .env.example .env   # прокси / HF_TOKEN при необходимости
  2. cd gen && docker compose up -d
  3. ./scripts/download_models.sh   # или положи веса в models/ вручную
  4. cd ../ui && docker compose up -d --build

Документация: docs/SETUP.md
EOF

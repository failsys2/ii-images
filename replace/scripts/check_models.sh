#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODELS="${ROOT}/../models"

ok=true
check() {
    if [[ -f "$1" ]]; then
        echo "✅ $2"
    else
        echo "❌ $2 — $1"
        ok=false
    fi
}

check "${MODELS}/BiRefNet/General.safetensors" "BiRefNet General"
check "${MODELS}/birefnet/birefnet.safetensors" "BiRefNet weights (source)"
check "${MODELS}/diffusion_models/FLUX1/flux1-schnell-Q4_0.gguf" "FLUX schnell GGUF"
check "${MODELS}/vae/ae.safetensors" "VAE"
check "${MODELS}/clip/clip_l.safetensors" "CLIP-L"
check "${MODELS}/clip/t5xxl_fp8_e4m3fn.safetensors" "T5"
check "${MODELS}/loras/flux_realism_dark.safetensors" "Realism LoRA"
check "${ROOT}/../custom_nodes/ComfyUI_BiRefNet_ll/__init__.py" "BiRefNet custom node"

$ok && echo "Все модели на месте." || { echo "Не хватает файлов выше."; exit 1; }

#!/usr/bin/env bash
# Проверяет только модели, нужные нашему workflow (не весь ../models)

II_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BASE="${II_ROOT}/../models"

REQUIRED=(
    "diffusion_models/FLUX1/flux1-schnell-Q4_0.gguf:100000000"
    "vae/ae.safetensors:100000000"
    "clip/clip_l.safetensors:100000000"
    "clip/t5xxl_fp8_e4m3fn.safetensors:100000000"
    "loras/flux_realism_dark.safetensors:10000000"
    "upscale_models/4x-UltraSharp.pth:10000000"
)

echo "======================================================================"
echo "Model check (gen stack) — $(date '+%Y-%m-%d %H:%M:%S')"
echo "======================================================================"

FAIL=0
for entry in "${REQUIRED[@]}"; do
    rel="${entry%%:*}"
    min="${entry##*:}"
    path="${BASE}/${rel}"
    if [[ ! -f "$path" ]]; then
        echo "[MISSING] $rel"
        ((FAIL++))
        continue
    fi
    size=$(stat -c%s "$path")
    human=$(du -sh "$path" | awk '{print $1}')
    if [[ "$size" -lt "$min" ]]; then
        echo "[BAD] $rel ($human) — слишком маленький"
        ((FAIL++))
    else
        echo "[OK] $rel ($human)"
    fi
done

echo "======================================================================"
if [[ "$FAIL" -gt 0 ]]; then
    echo "❌ Проблем: $FAIL — запустите: ./scripts/download_models.sh"
    exit 1
fi
echo "✅ Все нужные модели на месте"
exit 0

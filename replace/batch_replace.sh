#!/usr/bin/env bash
set -euo pipefail

II_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export II_ROOT

# shellcheck disable=SC1091
source "${II_ROOT}/scripts/lib.sh"
# shellcheck disable=SC1091
source "${II_ROOT}/scripts/thermal.sh"

PROFILE="$DEFAULT_PROFILE"
DRY_RUN=false
RESUME=false
PAIRS_SOURCE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --profile) PROFILE="$2"; shift 2 ;;
        --dry-run) DRY_RUN=true; shift ;;
        --resume)  RESUME=true; shift ;;
        -*) echo "Использование: ./batch_replace.sh [--profile fast|balanced|quality] pairs.txt"; exit 1 ;;
        *) PAIRS_SOURCE="$1"; shift ;;
    esac
done

[[ -z "$PAIRS_SOURCE" ]] && { echo "Использование: ./batch_replace.sh prompts/test_portrait_bgs.txt"; exit 1; }

declare -a PAIRS=()
while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" =~ ^# ]] && continue
    PAIRS+=("$line")
done < "$PAIRS_SOURCE"

TOTAL=${#PAIRS[@]}
[[ "$TOTAL" -eq 0 ]] && { echo "❌ Нет пар image|prompt"; exit 1; }

load_profile "$PROFILE"
echo "📊 $TOTAL задач | profile=$PROFILE mode=$PROFILE_MODE"
echo "📁 output → ${OUTPUT_DIR}/"
echo "------------------------------------------------------------"

if [[ "$DRY_RUN" == true ]]; then
    idx=1
    for pair in "${PAIRS[@]}"; do
        IFS='|' read -r img prompt <<< "$pair"
        echo "[$idx] $img → $(prompt_slug "$prompt")"
        ((idx++))
    done
    exit 0
fi

comfy_alive || { echo "❌ ComfyUI down. cd replace && docker compose up -d"; exit 1; }

idx=1
for pair in "${PAIRS[@]}"; do
    IFS='|' read -r img prompt <<< "$pair"
    [[ ! -f "$img" ]] && img="${II_ROOT}/${img}"
    [[ ! -f "$img" ]] && { echo "❌ [$idx] нет файла: $img"; ((idx++)); continue; }

    base=$(basename "$img" | sed 's/\.[^.]*$//')
    prefix="${base}_${PROFILE}_$(prompt_slug "$prompt")"

    if [[ "$RESUME" == true ]] && compgen -G "${OUTPUT_DIR}/${prefix}_"*.png >/dev/null 2>&1; then
        echo "⏭️  [$idx/$TOTAL] skip $prefix"
        ((idx++)); continue
    fi

    echo "🚀 [$idx/$TOTAL] $prefix"
    check_before_run
    image_file=$(stage_input "$img")
    seed=$(shuf -i 100000000000000-999999999999999 -n 1)
    resp=$(submit_prompt "$image_file" "$prompt" "$seed" "$prefix" "$PROFILE")

    if echo "$resp" | grep -q prompt_id; then
        wait_for_comfyui "$(echo "$resp" | jq -r '.prompt_id')"
        wait_until_cool
    else
        echo "❌ $resp"
    fi
    echo "------------------------------------------------------------"
    ((idx++))
done

echo "🎉 Готово → ${OUTPUT_DIR}/"

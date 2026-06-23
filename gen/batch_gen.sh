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
PROMPTS_SOURCE=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --profile) PROFILE="$2"; shift 2 ;;
        --dry-run) DRY_RUN=true; shift ;;
        --resume)  RESUME=true; shift ;;
        -*) echo "Использование: ./batch_gen.sh [--profile fast|balanced|quality] prompts.txt"; exit 1 ;;
        *) PROMPTS_SOURCE="$1"; shift ;;
    esac
done

[[ -z "$PROMPTS_SOURCE" ]] && { echo "Использование: ./batch_gen.sh prompts/tea_run.txt"; exit 1; }
[[ ! -f "$WORKFLOW" ]] && { echo "❌ Workflow: $WORKFLOW"; exit 1; }

declare -a PROMPTS_LIST=()
while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "$line" || "$line" =~ ^# ]] && continue
    PROMPTS_LIST+=("$line")
done < "$PROMPTS_SOURCE"

TOTAL=${#PROMPTS_LIST[@]}
[[ "$TOTAL" -eq 0 ]] && { echo "❌ Нет промптов"; exit 1; }

load_profile "$PROFILE"
echo "📊 $TOTAL промптов | profile=$PROFILE (${PROFILE_W}x${PROFILE_H}, steps=$PROFILE_STEPS)"
echo "📁 output → ${OUTPUT_DIR}/"
echo "------------------------------------------------------------"

if [[ "$DRY_RUN" == true ]]; then
    idx=1
    for p in "${PROMPTS_LIST[@]}"; do
        echo "[$idx] $(printf '%02d_%s' "$idx" "$(prompt_slug "$p")")"
        ((idx++))
    done
    exit 0
fi

comfy_alive || { echo "❌ ComfyUI down. cd gen && docker compose up -d"; exit 1; }

idx=1
for prompt in "${PROMPTS_LIST[@]}"; do
    prefix=$(printf "%02d_%s" "$idx" "$(prompt_slug "$prompt")")

    if [[ "$RESUME" == true ]] && compgen -G "${OUTPUT_DIR}/${prefix}_"*.png >/dev/null 2>&1; then
        echo "⏭️  [$idx/$TOTAL] skip $prefix"
        ((idx++)); continue
    fi

    echo "🚀 [$idx/$TOTAL] $prefix"
    check_before_run
    seed=$(shuf -i 100000000000000-999999999999999 -n 1)
    resp=$(submit_prompt "$prompt" "$seed" "$prefix" "$PROFILE")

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

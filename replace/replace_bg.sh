#!/usr/bin/env bash
set -euo pipefail

II_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export II_ROOT

# shellcheck disable=SC1091
source "${II_ROOT}/scripts/lib.sh"
# shellcheck disable=SC1091
source "${II_ROOT}/scripts/thermal.sh"

PROFILE="$DEFAULT_PROFILE"
IMAGE=""
PROMPT=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --profile) PROFILE="$2"; shift 2 ;;
        -*) echo "Использование: ./replace_bg.sh [--profile fast|balanced|quality] input.png \"prompt\""; exit 1 ;;
        *)
            if [[ -z "$IMAGE" ]]; then IMAGE="$1"
            elif [[ -z "$PROMPT" ]]; then PROMPT="$1"
            fi
            shift
            ;;
    esac
done

[[ -z "$IMAGE" || -z "$PROMPT" ]] && {
    echo "Использование: ./replace_bg.sh input/portrait.png \"new background description\""
    exit 1
}
[[ ! -f "$IMAGE" ]] && { echo "❌ Файл: $IMAGE"; exit 1; }

comfy_alive || {
    echo "❌ ComfyUI replace down. cd replace && docker compose up -d"
    exit 1
}

load_profile "$PROFILE"
check_before_run

IMAGE_FILE=$(stage_input "$IMAGE")
BASE=$(basename "$IMAGE" | sed 's/\.[^.]*$//')
SEED=$(shuf -i 100000000000000-999999999999999 -n 1)
PREFIX="${BASE}_${PROFILE}_$(prompt_slug "$PROMPT")"

echo "🖼️  $IMAGE_FILE | profile=$PROFILE mode=$PROFILE_MODE steps=$PROFILE_STEPS"
echo "🎲 seed=$SEED"
RESPONSE=$(submit_prompt "$IMAGE_FILE" "$PROMPT" "$SEED" "$PREFIX" "$PROFILE")

if echo "$RESPONSE" | grep -q prompt_id; then
    PROMPT_ID=$(echo "$RESPONSE" | jq -r '.prompt_id')
    wait_for_comfyui "$PROMPT_ID"
    wait_until_cool
    echo "📁 ${OUTPUT_DIR}/"
else
    echo "❌ $RESPONSE"
    exit 1
fi

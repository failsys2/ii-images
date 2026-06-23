#!/usr/bin/env bash
set -euo pipefail

II_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export II_ROOT

# shellcheck disable=SC1091
source "${II_ROOT}/scripts/lib.sh"
# shellcheck disable=SC1091
source "${II_ROOT}/scripts/thermal.sh"

PROFILE="$DEFAULT_PROFILE"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --profile) PROFILE="$2"; shift 2 ;;
        -*) echo "Использование: ./gen.sh [--profile fast|balanced|quality] \"prompt\""; exit 1 ;;
        *) PROMPT="$1"; shift ;;
    esac
done

[[ -z "${PROMPT:-}" ]] && { echo "Использование: ./gen.sh \"prompt\""; exit 1; }
comfy_alive || { echo "❌ ComfyUI down. cd gen && docker compose up -d"; exit 1; }

load_profile "$PROFILE"
check_before_run
SEED=$(shuf -i 100000000000000-999999999999999 -n 1)
PREFIX="gen_$(prompt_slug "$PROMPT")"

echo "🎲 seed=$SEED profile=$PROFILE ${PROFILE_W}x${PROFILE_H} steps=$PROFILE_STEPS"
RESPONSE=$(submit_prompt "$PROMPT" "$SEED" "$PREFIX" "$PROFILE")

if echo "$RESPONSE" | grep -q prompt_id; then
    PROMPT_ID=$(echo "$RESPONSE" | jq -r '.prompt_id')
    wait_for_comfyui "$PROMPT_ID"
    wait_until_cool
    echo "📁 ${OUTPUT_DIR}/"
else
    echo "❌ $RESPONSE"; exit 1
fi

#!/usr/bin/env bash

II_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODELS_DIR="${II_ROOT}/../models"
COMFY_URL="${COMFY_URL:-http://127.0.0.1:8188}"
WORKFLOW="${II_ROOT}/workflows/realistic_flux.json"
OUTPUT_DIR="${II_ROOT}/output"

# shellcheck disable=SC1091
source "${II_ROOT}/config/profiles.env"

load_profile() {
    local name="${1:-$DEFAULT_PROFILE}"
    local key="PROFILE_$(echo "$name" | tr '[:lower:]' '[:upper:]')"
    local spec="${!key:-}"
    if [[ -z "$spec" ]]; then
        echo "❌ Неизвестный профиль: $name (доступны: fast, balanced, quality)" >&2
        return 1
    fi
    IFS=: read -r PROFILE_W PROFILE_H PROFILE_STEPS PROFILE_UPSCALE <<< "$spec"
}

prompt_slug() {
    echo "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]\+/_/g' | sed 's/^_//;s/_$//' | cut -c1-40
}

build_api_payload() {
    local prompt="$1" seed="$2" prefix="$3" profile="$4"
    load_profile "$profile" || return 1

    local full_prompt="${prompt}${QUALITY_SUFFIX}"
    local upscale_node='["7", 0]'
    if [[ "$PROFILE_UPSCALE" == "yes" ]]; then
        upscale_node='["11", 0]'
    fi

    jq \
        --arg prompt "$full_prompt" \
        --argjson seed "$seed" \
        --argjson w "$PROFILE_W" \
        --argjson h "$PROFILE_H" \
        --argjson steps "$PROFILE_STEPS" \
        --arg prefix "$prefix" \
        --argjson images "$upscale_node" \
        '{
            prompt: (
                .["3"].inputs.text = $prompt |
                .["4"].inputs.width = $w |
                .["4"].inputs.height = $h |
                .["5"].inputs.seed = $seed |
                .["5"].inputs.steps = $steps |
                .["5"].inputs.scheduler = "sgm_uniform" |
                .["10"].inputs.filename_prefix = $prefix |
                .["10"].inputs.images = $images
            )
        }' \
        "$WORKFLOW"
}

submit_prompt() {
    local prompt="$1" seed="$2" prefix="$3" profile="$4"
    build_api_payload "$prompt" "$seed" "$prefix" "$profile" |
        curl -s -X POST -H "Content-Type: application/json" -d @- "${COMFY_URL}/api/prompt"
}

wait_for_comfyui() {
    local p_id="$1"
    echo "⏳ Ожидание рендера ID: $p_id..."
    while true; do
        local hist
        hist=$(curl -s "${COMFY_URL}/history/${p_id}")
        if [[ -n "$hist" && "$hist" != "{}" ]]; then
            echo "✅ Готово: $p_id"
            return 0
        fi
        sleep 15
    done
}

comfy_alive() {
    curl -sf "${COMFY_URL}/system_stats" >/dev/null 2>&1
}

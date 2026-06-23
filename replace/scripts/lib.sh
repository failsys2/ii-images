#!/usr/bin/env bash

II_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MODELS_DIR="${II_ROOT}/../models"
COMFY_URL="${COMFY_URL:-http://127.0.0.1:8189}"
INPUT_DIR="${II_ROOT}/input"
OUTPUT_DIR="${II_ROOT}/output"

WORKFLOW_COMPOSITE="${II_ROOT}/workflows/bg_replace_composite.json"
WORKFLOW_BALANCED="${II_ROOT}/workflows/bg_replace_balanced.json"
WORKFLOW_INPAINT="${II_ROOT}/workflows/bg_replace_inpaint.json"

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
    IFS=: read -r PROFILE_W PROFILE_H PROFILE_STEPS PROFILE_UPSCALE PROFILE_MODE <<< "$spec"
}

workflow_for_mode() {
    case "$PROFILE_MODE" in
        composite) echo "$WORKFLOW_COMPOSITE" ;;
        balanced)  echo "$WORKFLOW_BALANCED" ;;
        inpaint)   echo "$WORKFLOW_INPAINT" ;;
        *) echo "$WORKFLOW_COMPOSITE" ;;
    esac
}

prompt_slug() {
    echo "$1" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9]\+/_/g' | sed 's/^_//;s/_$//' | cut -c1-40
}

image_dims() {
    identify -format '%w %h' "$1" 2>/dev/null || echo "800 800"
}

stage_input() {
    local src="$1"
    local base
    base=$(basename "$src")
    mkdir -p "$INPUT_DIR"
    if [[ "$(readlink -f "$src" 2>/dev/null || realpath "$src")" != "$(readlink -f "$INPUT_DIR/$base" 2>/dev/null || echo "")" ]]; then
        cp -f "$src" "$INPUT_DIR/$base"
    fi
    echo "$base"
}

build_api_payload() {
    local image_file="$1" prompt="$2" seed="$3" prefix="$4" profile="$5"
    load_profile "$profile" || return 1

    local wf
    wf=$(workflow_for_mode)
    [[ -f "$wf" ]] || { echo "❌ Workflow: $wf" >&2; return 1; }

    local full_prompt="${prompt}${BG_SUFFIX}"
    [[ "$PROFILE_MODE" == "balanced" ]] && full_prompt="${full_prompt}${EDGE_SUFFIX}"

    local w h
    read -r w h <<< "$(image_dims "${INPUT_DIR}/${image_file}")"

    case "$PROFILE_MODE" in
        composite)
            jq \
                --arg prompt "$full_prompt" \
                --argjson seed "$seed" \
                --argjson w "$w" \
                --argjson h "$h" \
                --argjson steps "$PROFILE_STEPS" \
                --arg prefix "$prefix" \
                --arg image "$image_file" \
                --argjson mask_w "$PROFILE_W" \
                --argjson mask_h "$PROFILE_H" \
                '{
                    prompt: (
                        .["3"].inputs.text = $prompt |
                        .["4"].inputs.width = $w |
                        .["4"].inputs.height = $h |
                        .["5"].inputs.seed = $seed |
                        .["5"].inputs.steps = $steps |
                        .["5"].inputs.scheduler = "sgm_uniform" |
                        .["10"].inputs.filename_prefix = $prefix |
                        .["20"].inputs.image = $image |
                        .["22"].inputs.width = $mask_w |
                        .["22"].inputs.height = $mask_h
                    )
                }' "$wf"
            ;;
        balanced)
            jq \
                --arg prompt "$full_prompt" \
                --argjson seed "$seed" \
                --argjson w "$w" \
                --argjson h "$h" \
                --argjson steps "$PROFILE_STEPS" \
                --arg prefix "$prefix" \
                --arg image "$image_file" \
                --argjson mask_w "$PROFILE_W" \
                --argjson mask_h "$PROFILE_H" \
                '{
                    prompt: (
                        .["3"].inputs.text = $prompt |
                        .["4"].inputs.width = $w |
                        .["4"].inputs.height = $h |
                        .["5"].inputs.seed = $seed |
                        .["5"].inputs.steps = $steps |
                        .["5"].inputs.scheduler = "sgm_uniform" |
                        .["10"].inputs.filename_prefix = $prefix |
                        .["20"].inputs.image = $image |
                        .["22"].inputs.width = $mask_w |
                        .["22"].inputs.height = $mask_h |
                        .["28"].inputs.seed = ($seed + 1) |
                        .["28"].inputs.scheduler = "sgm_uniform"
                    )
                }' "$wf"
            ;;
        inpaint)
            jq \
                --arg prompt "$full_prompt" \
                --argjson seed "$seed" \
                --argjson steps "$PROFILE_STEPS" \
                --arg prefix "$prefix" \
                --arg image "$image_file" \
                --argjson mask_w "$PROFILE_W" \
                --argjson mask_h "$PROFILE_H" \
                '{
                    prompt: (
                        .["3"].inputs.text = $prompt |
                        .["5"].inputs.seed = $seed |
                        .["5"].inputs.steps = $steps |
                        .["5"].inputs.scheduler = "sgm_uniform" |
                        .["10"].inputs.filename_prefix = $prefix |
                        .["20"].inputs.image = $image |
                        .["22"].inputs.width = $mask_w |
                        .["22"].inputs.height = $mask_h
                    )
                }' "$wf"
            ;;
    esac
}

submit_prompt() {
    local image_file="$1" prompt="$2" seed="$3" prefix="$4" profile="$5"
    build_api_payload "$image_file" "$prompt" "$seed" "$prefix" "$profile" |
        curl -s -X POST -H "Content-Type: application/json" -d @- "${COMFY_URL}/api/prompt"
}

wait_for_comfyui() {
    local p_id="$1"
    # shellcheck disable=SC1091
    source "${II_ROOT}/scripts/thermal.sh" 2>/dev/null || true
    echo "⏳ Ожидание рендера ID: $p_id..."
    while true; do
        if declare -f check_before_run >/dev/null 2>&1; then
            local temp
            temp=$(get_cpu_temp 2>/dev/null || echo 0)
            if [[ "$temp" -gt "${MAX_TEMP:-78}" ]]; then
                echo "🌡️  ${temp}°C — пауза ComfyUI..."
                docker pause comfyui-replace-server 2>/dev/null || true
                wait_until_cool 2>/dev/null || sleep 30
                docker unpause comfyui-replace-server 2>/dev/null || true
            fi
        fi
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

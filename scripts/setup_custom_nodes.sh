#!/usr/bin/env bash
# Клонирует custom nodes, нужные gen + replace. Запуск из корня репо.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CN="${ROOT}/custom_nodes"
mkdir -p "$CN"

clone() {
  local dir="$1" url="$2"
  if [[ -d "${CN}/${dir}/.git" ]]; then
    echo "✓ ${dir}"
    return
  fi
  git clone --depth 1 "$url" "${CN}/${dir}"
}

clone ComfyUI-GGUF https://github.com/city96/ComfyUI-GGUF
clone ComfyUI_BiRefNet_ll https://github.com/lldacing/ComfyUI_BiRefNet_ll

echo "Готово. При необходимости: pip в контейнере — replace/scripts/setup_container.sh"

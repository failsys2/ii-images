#!/usr/bin/env bash
# Тонкий оркестратор модулей ii-images
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LIST="${ROOT}/stack/modules.list"

cmd="${1:-}"
shift || true

known() { [[ -f "$LIST" ]] && grep -v '^#' "$LIST" | grep -v '^$' || true; }

do_up() {
  for m in "$@"; do
    [[ -d "${ROOT}/${m}" ]] || { echo "нет модуля: $m"; exit 1; }
    echo "▶ up $m"
    (cd "${ROOT}/${m}" && docker compose up -d)
  done
}

do_down() {
  for m in $(known); do
    if docker compose -f "${ROOT}/${m}/docker-compose.yml" ps -q 2>/dev/null | grep -q .; then
      echo "■ down $m"
      (cd "${ROOT}/${m}" && docker compose down) || true
    fi
  done
}

do_status() {
  for m in $(known); do
    echo "— $m"
    (cd "${ROOT}/${m}" 2>/dev/null && docker compose ps) || echo "  (skip)"
  done
}

check_exclusive() {
  local comfy=0
  for m in "$@"; do
    [[ "$m" == "ui" ]] && continue
    grep -q 'exclusive_group: comfy' "${ROOT}/${m}/module.yaml" 2>/dev/null && ((comfy++)) || true
  done
  if [[ "$comfy" -gt 1 ]]; then
    echo "⚠️  Два ComfyUI (gen+replace) — не гонять одновременно на CPU"
    exit 1
  fi
}

case "$cmd" in
  up)
    mods=("$@")
    [[ ${#mods[@]} -eq 0 ]] && mods=(ui)
    check_exclusive "${mods[@]}"
    do_up "${mods[@]}"
    ;;
  down) do_down ;;
  status) do_status ;;
  *)
    echo "Использование: $0 {up|down|status} [gen|replace|ui ...]"
    echo "  ./stack/compose.sh up ui replace"
    echo "  ./stack/compose.sh up gen ui"
    exit 1
    ;;
esac

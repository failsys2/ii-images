#!/usr/bin/env bash
# Смоук-тесты UI в контейнере. На хосте — только docker, без npm/pip.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LAN_IP="$(ip -4 -o addr show scope global 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -1)"
[[ -z "$LAN_IP" ]] && LAN_IP="$(hostname -i 2>/dev/null | awk '{print $1}')"
[[ -n "$LAN_IP" ]] || { echo "не могу определить LAN IP"; exit 1; }

export UI_URL_127="${UI_URL_127:-http://127.0.0.1:8080}"
export UI_URL_LAN="${UI_URL_LAN:-http://${LAN_IP}:8080}"

if ! curl -sf "${UI_URL_127}/api/config" >/dev/null; then
  echo "UI не отвечает на ${UI_URL_127} — сначала: cd ui && docker compose up -d"
  exit 1
fi

echo "▶ тесты: ${UI_URL_127} и ${UI_URL_LAN}"
cd "$ROOT"
docker compose build test
docker compose run --rm test

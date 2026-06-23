#!/usr/bin/env bash
# ponytail: k10temp Tctl primary; thinkpad CPU fallback; global MAX_TEMP gate

_thermal_cfg() {
    local root="${II_ROOT:-.}"
    # shellcheck disable=SC1091
    source "${root}/config/thermal.env"
}

get_cpu_temp() {
    local t
    t=$(sensors -u 2>/dev/null | awk '
        /^k10temp-pci/ { chip=1; next }
        chip && /temp1_input/ { printf "%.0f", $2; exit }
    ')
    if [[ -n "$t" && "$t" -gt 0 ]]; then
        echo "$t"
        return
    fi
    t=$(sensors 2>/dev/null | awk -F'[:+°C ]' '/^CPU:/ { print $3; exit }')
    [[ -n "$t" ]] && echo "$t" || echo "0"
}

_log_thermal() {
    local msg="$1"
    _thermal_cfg
    mkdir -p "$(dirname "$THERMAL_LOG")"
    echo "$(date '+%Y-%m-%d %H:%M:%S') $msg" >> "$THERMAL_LOG"
}

check_before_run() {
    _thermal_cfg
    local temp
    temp=$(get_cpu_temp)
    _log_thermal "check temp=${temp}C max=${MAX_TEMP}"
    if [[ "$temp" -gt "$MAX_TEMP" ]]; then
        echo "🌡️  CPU ${temp}°C > ${MAX_TEMP}°C — ждём остывания..."
        wait_until_cool
    fi
}

wait_until_cool() {
    _thermal_cfg
    local temp
    while true; do
        temp=$(get_cpu_temp)
        if [[ "$temp" -le "$COOL_THRESHOLD" ]]; then
            _log_thermal "cool ok temp=${temp}C"
            return 0
        fi
        echo "   🌡️  ${temp}°C > ${COOL_THRESHOLD}°C — пауза ${POLL_INTERVAL}s"
        _log_thermal "cooling temp=${temp}C"
        sleep "$POLL_INTERVAL"
    done
}

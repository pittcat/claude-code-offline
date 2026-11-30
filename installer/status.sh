#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd); release_root=$(cd -- "$script_dir/.." && pwd); . "$script_dir/lifecycle.sh"
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"; state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"; pid_file=$(cc_pid_file); pid=''; running=0; healthy=0
[ -f "$pid_file" ] && pid=$(cat "$pid_file" 2>/dev/null || true); [ -n "$pid" ] && cc_pid_is_adapter "$pid" && running=1
if [ -f "$config_home/config.env" ]; then set -a; . "$config_home/config.env"; set +a; "$release_root/adapter/healthcheck.sh" "${ADAPTER_HOST:-127.0.0.1}" "${ADAPTER_PORT:-4000}" 2 >/dev/null 2>&1 && healthy=1 || true; fi
printf 'running=%s healthy=%s pid=%s config=%s state=%s\n' "$running" "$healthy" "${pid:-none}" "$config_home" "$state_home"
[ "$running" -eq 1 ] && [ "$healthy" -eq 1 ]

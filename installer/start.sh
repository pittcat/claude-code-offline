#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd); release_root=$(cd -- "$script_dir/.." && pwd)
. "$script_dir/lib-common.sh"; . "$script_dir/lifecycle.sh"
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"; state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"; config_file="$config_home/config.env"; adapter_file="$config_home/adapter.yaml"
[ -f "$config_file" ] || cc_die 'not configured; run configure.sh'; [ -f "$adapter_file" ] || cc_die 'adapter.yaml missing; rerun configure.sh'
set -a; . "$config_file"; set +a; mkdir -p "$state_home/logs"; pid_file=$(cc_pid_file)
if [ -f "$pid_file" ]; then pid=$(cat "$pid_file" 2>/dev/null || true); if cc_pid_is_adapter "$pid"; then "$release_root/adapter/healthcheck.sh" "$ADAPTER_HOST" "$ADAPTER_PORT" 3 >/dev/null 2>&1 && { printf 'adapter already running pid=%s\n' "$pid"; exit 0; }; cc_die "adapter process exists but healthcheck fails (pid=$pid)"; fi; rm -f "$pid_file"; fi
cc_port_in_use "$ADAPTER_HOST" "$ADAPTER_PORT" && cc_die "port already in use: $ADAPTER_HOST:$ADAPTER_PORT"
log="$state_home/logs/adapter.log"; : >>"$log"; chmod 600 "$log" 2>/dev/null || true
nohup "$release_root/adapter/launch.sh" "$adapter_file" >>"$log" 2>&1 & pid=$!
printf '%s\n' "$pid" >"$pid_file"; chmod 600 "$pid_file" 2>/dev/null || true
end=$((SECONDS + ${ADAPTER_START_TIMEOUT:-300}))
while [ "$SECONDS" -lt "$end" ]; do
  if ! cc_pid_running "$pid"; then tail -n 60 "$log" | "$script_dir/redact-secrets.sh" >&2 || true; rm -f "$pid_file"; cc_die 'adapter exited during startup'; fi
  "$release_root/adapter/healthcheck.sh" "$ADAPTER_HOST" "$ADAPTER_PORT" 2 >/dev/null 2>&1 && { printf 'adapter running pid=%s url=http://%s:%s\n' "$pid" "$ADAPTER_HOST" "$ADAPTER_PORT"; exit 0; }
  sleep 1
done
tail -n 60 "$log" | "$script_dir/redact-secrets.sh" >&2 || true; cc_die 'adapter healthcheck timed out'

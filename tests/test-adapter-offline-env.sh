#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Requires an installed, configured kit. Verifies LiteLLM offline-mode guards are
# active and that LiteLLM does not attempt its remote catalog/release fetches,
# while preserving the deployment proxy environment for the configured upstream.
program_root="${CC_OFFLINE_PROGRAM_ROOT:-$HOME/.local/opt/cc-offline-kit}"
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"
state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"
config_file="$config_home/config.env"
[ -f "$config_file" ] || { echo 'missing config.env' >&2; exit 2; }
set -a; . "$config_file"; set +a
log_file="$state_home/logs/adapter.log"
[ -f "$log_file" ] || : >"$log_file"
log_lines=$(wc -l <"$log_file")

cleanup() { "$program_root/current/scripts/stop.sh" >/dev/null 2>&1 || true; }
trap cleanup EXIT
"$program_root/current/scripts/stop.sh" >/dev/null 2>&1 || true
env -u NO_PROXY -u no_proxy \
  http_proxy=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 \
  HTTP_PROXY=http://127.0.0.1:9 HTTPS_PROXY=http://127.0.0.1:9 \
  "$program_root/current/scripts/start.sh" >/dev/null

pid=$(cat "$state_home/adapter.pid")
tr '\0' '\n' <"/proc/$pid/environ" | grep -qx 'LITELLM_OFFLINE_MODE=true'
tr '\0' '\n' <"/proc/$pid/environ" | grep -qx 'LITELLM_LOCAL_MODEL_COST_MAP=true'
tr '\0' '\n' <"/proc/$pid/environ" | grep -qx 'http_proxy=http://127.0.0.1:9'

new_log=$(tail -n "+$((log_lines + 1))" "$log_file")
if printf '%s\n' "$new_log" | grep -Eq 'raw\.githubusercontent\.com|model_prices_and_context_window|latest.release'; then
  echo 'LiteLLM attempted remote catalog/release fetch in offline mode' >&2
  printf '%s\n' "$new_log" | tail -80 >&2
  exit 1
fi
printf 'adapter offline-env test passed\n'

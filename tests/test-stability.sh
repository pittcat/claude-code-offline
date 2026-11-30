#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
  cat <<'USAGE'
usage: tests/test-stability.sh [--duration-seconds N] [--interval-seconds N] [--requests]

Runs a bounded adapter stability probe using the installed user configuration.
Default: 300 seconds, health every 5 seconds, plus one simple inference request
per interval. Use --duration-seconds 3600 for the release soak test.
USAGE
}

duration=300 interval=5 do_requests=1
while [ "$#" -gt 0 ]; do
  case "$1" in
    --duration-seconds) duration="$2"; shift 2 ;;
    --interval-seconds) interval="$2"; shift 2 ;;
    --no-requests) do_requests=0; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done
printf '%s' "$duration" | grep -Eq '^[0-9]+$' || { echo 'invalid duration' >&2; exit 2; }
printf '%s' "$interval" | grep -Eq '^[0-9]+$' || { echo 'invalid interval' >&2; exit 2; }

config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"
program_root="${CC_OFFLINE_PROGRAM_ROOT:-$HOME/.local/opt/cc-offline-kit}"
[ -f "$config_home/config.env" ] || { echo 'missing config.env' >&2; exit 2; }
set -a; . "$config_home/config.env"; set +a
release="$program_root/current"
[ -x "$release/adapter/healthcheck.sh" ] || { echo 'missing installed adapter healthcheck' >&2; exit 2; }

start_ts=$(date +%s); end=$((start_ts + duration)); iterations=0; health_failures=0; request_failures=0
while [ "$(date +%s)" -lt "$end" ]; do
  iterations=$((iterations + 1))
  "$release/adapter/healthcheck.sh" "$ADAPTER_HOST" "$ADAPTER_PORT" 3 >/dev/null 2>&1 || health_failures=$((health_failures + 1))
  if [ "$do_requests" -eq 1 ]; then
    payload='{"model":"claude-code","max_tokens":16,"messages":[{"role":"user","content":"Reply exactly OK"}]}'
    curl -fsS --noproxy '*' --max-time 30 \
      -H "Authorization: Bearer $LOCAL_ADAPTER_KEY" \
      -H 'Content-Type: application/json' \
      -H 'anthropic-version: 2023-06-01' \
      -d "$payload" "http://$ADAPTER_HOST:$ADAPTER_PORT/v1/messages" >/dev/null 2>&1 || request_failures=$((request_failures + 1))
  fi
  sleep "$interval"
done
printf 'stability duration=%ss iterations=%s health_failures=%s request_failures=%s\n' "$duration" "$iterations" "$health_failures" "$request_failures"
[ "$health_failures" -eq 0 ] && [ "$request_failures" -eq 0 ]

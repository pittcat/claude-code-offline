#!/usr/bin/env bash
set -euo pipefail
self_path=$(readlink -f "${BASH_SOURCE[0]}"); bin_dir=$(cd -- "$(dirname -- "$self_path")" && pwd); release_root=$(cd -- "$bin_dir/.." && pwd)
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"; config_file="$config_home/config.env"
if [ "${1:-}" = doctor ]; then shift; exec "$release_root/scripts/doctor.sh" "$@"; fi
[ -f "$config_file" ] || { echo 'cc-offline-kit is not configured; run configure.sh' >&2; exit 2; }
set -a; . "$config_file"; set +a
"$release_root/adapter/healthcheck.sh" "$ADAPTER_HOST" "$ADAPTER_PORT" 2 >/dev/null 2>&1 || "$release_root/scripts/start.sh" >/dev/null
export ANTHROPIC_BASE_URL="http://$ADAPTER_HOST:$ADAPTER_PORT" ANTHROPIC_AUTH_TOKEN="$LOCAL_ADAPTER_KEY" ANTHROPIC_MODEL="${CLAUDE_MODEL_ALIAS:-claude-code}"
unset ANTHROPIC_API_KEY
if [ -z "${CLAUDE_CONFIG_DIR:-}" ]; then export CLAUDE_CONFIG_DIR="$config_home"; fi
export DISABLE_TELEMETRY=1 DISABLE_ERROR_REPORTING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
case ":$PATH:" in
  *":$release_root/bin:"*) ;;
  *) export PATH="$release_root/bin:$PATH" ;;
esac
case ":$PATH:" in
  *":$release_root/runtime/python/bin:"*) ;;
  *) export PATH="$release_root/runtime/python/bin:$PATH" ;;
esac
export NO_PROXY="127.0.0.1,localhost${NO_PROXY:+,$NO_PROXY}"
export no_proxy="$NO_PROXY"
exec "$release_root/bin/claude" "$@"

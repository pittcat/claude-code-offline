#!/usr/bin/env bash
set -euo pipefail
bin_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd); release_root=$(cd -- "$bin_dir/.." && pwd)
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"; config_file="$config_home/config.env"
if [ "${1:-}" = doctor ]; then shift; exec "$release_root/scripts/doctor.sh" "$@"; fi
[ -f "$config_file" ] || { echo 'cc-offline-kit is not configured; run configure.sh' >&2; exit 2; }
set -a; . "$config_file"; set +a
"$release_root/adapter/healthcheck.sh" "$ADAPTER_HOST" "$ADAPTER_PORT" 2 >/dev/null 2>&1 || "$release_root/scripts/start.sh" >/dev/null
export ANTHROPIC_BASE_URL="http://$ADAPTER_HOST:$ADAPTER_PORT" ANTHROPIC_AUTH_TOKEN="$LOCAL_ADAPTER_KEY" ANTHROPIC_MODEL="${CLAUDE_MODEL_ALIAS:-claude-code}"
unset ANTHROPIC_API_KEY
export NO_PROXY="127.0.0.1,localhost${NO_PROXY:+,$NO_PROXY}" no_proxy="$NO_PROXY"
exec "$release_root/bin/claude" "$@"

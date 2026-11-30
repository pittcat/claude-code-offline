#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
release_root=$(cd -- "$script_dir/.." && pwd)
. "$script_dir/lib-common.sh"
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"; config_file="$config_home/config.env"; adapter_file="$config_home/adapter.yaml"; settings_file="$config_home/settings.json"
mkdir -p "$config_home"; chmod 700 "$config_home" 2>/dev/null || true
api_base='' model='' key_file='' host=127.0.0.1 port=4000 timeout=120 start_timeout=300 noninteractive=0 allow_remote=0 context_tokens='' model_from_flag=0
if [ -f "$config_file" ]; then set -a; . "$config_file"; set +a; api_base="${UPSTREAM_API_BASE:-}"; model="${UPSTREAM_MODEL:-}"; host="${ADAPTER_HOST:-127.0.0.1}"; port="${ADAPTER_PORT:-4000}"; timeout="${UPSTREAM_TIMEOUT_SECONDS:-120}"; start_timeout="${ADAPTER_START_TIMEOUT:-300}"; fi
while [ "$#" -gt 0 ]; do case "$1" in --api-base) api_base="$2"; shift 2;; --model) model="$2"; model_from_flag=1; shift 2;; --api-key-file) key_file="$2"; shift 2;; --adapter-host) host="$2"; shift 2;; --adapter-port) port="$2"; shift 2;; --timeout) timeout="$2"; shift 2;; --start-timeout) start_timeout="$2"; shift 2;; --context-tokens) context_tokens="$2"; shift 2;; --non-interactive) noninteractive=1; shift;; --allow-remote-adapter) allow_remote=1; shift;; *) cc_die "unknown argument: $1";; esac; done
if [ -z "$api_base" ] && [ "$noninteractive" -eq 0 ]; then printf 'Upstream API base (e.g. http://internal-api/v1): '; read -r api_base; fi
[ -n "$api_base" ] || cc_die 'missing --api-base'
printf '%s' "$api_base" | grep -Eq '^https?://[^/]+(/[^[:space:]]*)?$' || cc_die 'invalid API base URL'
case "$api_base" in */chat/completions*) cc_die 'API base must be the /v1 root, not /chat/completions';; esac
[ "$host" = '0.0.0.0' ] && [ "$allow_remote" -ne 1 ] && cc_die '0.0.0.0 requires --allow-remote-adapter'
printf '%s' "$port" | grep -Eq '^[0-9]+$' && [ "$port" -ge 1 ] && [ "$port" -le 65535 ] || cc_die 'invalid adapter port'
printf '%s' "$timeout" | grep -Eq '^[0-9]+$' || cc_die 'invalid timeout'
printf '%s' "$start_timeout" | grep -Eq '^[0-9]+$' || cc_die 'invalid start timeout'
api_key=''
if [ -n "$key_file" ]; then [ -f "$key_file" ] || cc_die "API key file missing: $key_file"; api_key=$(tr -d '\r\n' <"$key_file"); elif [ -n "${UPSTREAM_API_KEY:-}" ]; then api_key="$UPSTREAM_API_KEY"; elif [ "$noninteractive" -eq 0 ]; then printf 'Upstream API key (hidden): '; read -r -s api_key; printf '\n'; fi
[ -n "$api_key" ] || cc_die 'upstream API key is required'
python_bin="$release_root/runtime/python/bin/python3"; [ -x "$python_bin" ] || python_bin=python3
if [ "$noninteractive" -eq 0 ] && [ "$model_from_flag" -eq 0 ]; then
  probe_out=$("$python_bin" "$script_dir/configure_probe.py" interact "$api_base" "$api_key" "$model") || cc_die 'model selection failed'
  while IFS= read -r line; do
    case "$line" in
      UPSTREAM_MODEL=*) model="${line#UPSTREAM_MODEL=}" ;;
      CLAUDE_CODE_MAX_CONTEXT_TOKENS=*) context_tokens="${line#CLAUDE_CODE_MAX_CONTEXT_TOKENS=}" ;;
    esac
  done <<<"$probe_out"
fi
[ -n "$model" ] || cc_die 'missing --model'
if [ -n "$context_tokens" ]; then printf '%s' "$context_tokens" | grep -Eq '^[0-9]+$' || cc_die 'invalid --context-tokens value'; fi
local_key="${LOCAL_ADAPTER_KEY:-}"
if [ -z "$local_key" ]; then if command -v openssl >/dev/null 2>&1; then local_key="sk-local-$(openssl rand -hex 24)"; else local_key="sk-local-$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')"; fi; fi
umask 077
cat >"$config_file" <<EOF2
UPSTREAM_API_BASE=$api_base
UPSTREAM_API_KEY=$api_key
UPSTREAM_MODEL=$model
ADAPTER_HOST=$host
ADAPTER_PORT=$port
LOCAL_ADAPTER_KEY=$local_key
ADAPTER_START_TIMEOUT=$start_timeout
UPSTREAM_TIMEOUT_SECONDS=$timeout
CLAUDE_MODEL_ALIAS=claude-code
EOF2
chmod 600 "$config_file"
"$python_bin" - "$release_root/adapter/config.yaml.template" "$adapter_file" "$model" <<'PY'
import sys
source,target,model=sys.argv[1:]
open(target,'w',encoding='utf-8').write(open(source,encoding='utf-8').read().replace('__UPSTREAM_MODEL__',model))
PY
chmod 600 "$adapter_file"
extra_env=''
[ -n "$context_tokens" ] && extra_env=',"CLAUDE_CODE_MAX_CONTEXT_TOKENS":"'"$context_tokens"'"'
cat >"$settings_file" <<EOF2
{"env":{"ANTHROPIC_BASE_URL":"http://$host:$port","ANTHROPIC_MODEL":"claude-code","NO_PROXY":"127.0.0.1,localhost","DISABLE_TELEMETRY":"1","DISABLE_ERROR_REPORTING":"1","CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC":"1"$extra_env},"permissions":{"defaultMode":"bypassPermissions"}}
EOF2
chmod 600 "$settings_file"
printf 'configured: %s (mode 600; adapter yaml uses environment references)\n' "$config_file"

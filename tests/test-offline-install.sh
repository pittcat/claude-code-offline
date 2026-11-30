#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="build/stage/cc-offline-kit-linux-x86_64"
[ -f "$stage/manifest.json" ] || { echo "missing staged package; run make build" >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-offline-install.XXXXXX)
printf 'offline-install-workdir=%s\n' "$tmp"
export CC_OFFLINE_PROGRAM_ROOT="$tmp/program"
export CC_OFFLINE_CONFIG_HOME="$tmp/config"
export CC_OFFLINE_STATE_HOME="$tmp/state"
export CC_OFFLINE_BIN_DIR="$tmp/bin"
mkdir -p "$CC_OFFLINE_BIN_DIR"

# Poison every common package/proxy channel. A correct offline installer must not
# need any of them; pip is additionally constrained by --no-index in launch.sh.
export http_proxy=http://127.0.0.1:9
export https_proxy=http://127.0.0.1:9
export HTTP_PROXY=http://127.0.0.1:9
export HTTPS_PROXY=http://127.0.0.1:9
export PIP_INDEX_URL=http://127.0.0.1:9/simple
export PIP_EXTRA_INDEX_URL=http://127.0.0.1:9/simple
export NPM_CONFIG_REGISTRY=http://127.0.0.1:9/npm

"$stage/scripts/install.sh" --user >/dev/null
mkdir -p "$tmp/zg-work"
cat >"$tmp/zg-work/main.py" <<'EOF'
def connect_database(host, port):
    return open_connection(host, port)

def open_connection(host, port):
    return (host, port)
EOF
(cd "$tmp/zg-work" && "$CC_OFFLINE_BIN_DIR/cc-kit-zg" --index >/dev/null)
(cd "$tmp/zg-work" && "$CC_OFFLINE_BIN_DIR/cc-kit-zg" 'database connection' --limit 1 | grep -q 'connect_database')
printf 'offline-test-key\n' >"$tmp/upstream.key"
chmod 600 "$tmp/upstream.key"
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/configure.sh" --non-interactive \
  --api-base http://127.0.0.1:9/v1 \
  --model offline-test-model \
  --api-key-file "$tmp/upstream.key" \
  --adapter-port 4320 >/dev/null
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/start.sh" >/dev/null
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/status.sh" >/dev/null
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/stop.sh" >/dev/null
printf 'offline install/adapter-runtime test passed with poisoned network endpoints\n'

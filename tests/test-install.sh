#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

package_root="${1:-}"
if [ -z "$package_root" ]; then
  printf 'usage: %s <unpacked-package-root>\n' "$0" >&2
  exit 2
fi
if [ ! -x "$package_root/scripts/install.sh" ]; then
  printf 'package root lacks scripts/install.sh: %s\n' "$package_root" >&2
  exit 2
fi

tmp=$(mktemp -d /tmp/cc-kit-install-test.XXXXXX)
trap 'printf "install-test-workdir=%s\n" "$tmp"' EXIT
export CC_OFFLINE_PROGRAM_ROOT="$tmp/program"
export CC_OFFLINE_CONFIG_HOME="$tmp/config"
export CC_OFFLINE_STATE_HOME="$tmp/state"
export CC_OFFLINE_BIN_DIR="$tmp/bin"
mkdir -p "$CC_OFFLINE_BIN_DIR"

"$package_root/scripts/install.sh" --user
[ -L "$CC_OFFLINE_PROGRAM_ROOT/current" ]
[ -x "$CC_OFFLINE_PROGRAM_ROOT/current/bin/claude" ]
[ -x "$CC_OFFLINE_BIN_DIR/cc" ]

# Repeated installation must succeed without replacing user configuration.
"$package_root/scripts/install.sh" --user

key_file="$tmp/upstream.key"
printf 'test-upstream-key-not-real\n' >"$key_file"
chmod 600 "$key_file"
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/configure.sh" \
  --api-base http://127.0.0.1:9/v1 \
  --model test-model \
  --api-key-file "$key_file"

[ -f "$CC_OFFLINE_CONFIG_HOME/config.env" ]
perm=$(stat -c '%a' "$CC_OFFLINE_CONFIG_HOME/config.env")
[ "$perm" = 600 ]
rg -q 'UPSTREAM_MODEL=test-model' "$CC_OFFLINE_CONFIG_HOME/config.env"
rg -q 'os.environ/UPSTREAM_API_KEY' "$CC_OFFLINE_CONFIG_HOME/adapter.yaml"
if rg -q 'test-upstream-key-not-real' "$CC_OFFLINE_CONFIG_HOME/adapter.yaml"; then
  printf 'FAIL: adapter yaml contains literal upstream key\n' >&2
  exit 1
fi

printf 'install/config smoke test passed\n'

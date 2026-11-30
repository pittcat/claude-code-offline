#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

stage="build/stage/cc-offline-kit-linux-x86_64"
if [ ! -f "$stage/manifest.json" ]; then
  echo "missing staged package: $stage (run make build first)" >&2
  exit 2
fi

tmp=$(mktemp -d /tmp/cc-kit-lifecycle-test.XXXXXX)
printf 'lifecycle-test-workdir=%s\n' "$tmp"
export CC_OFFLINE_PROGRAM_ROOT="$tmp/program"
export CC_OFFLINE_CONFIG_HOME="$tmp/config"
export CC_OFFLINE_STATE_HOME="$tmp/state"
export CC_OFFLINE_BIN_DIR="$tmp/bin"
mkdir -p "$CC_OFFLINE_BIN_DIR" "$CC_OFFLINE_STATE_HOME"

make_variant() {
  local version="$1" mode="$2" output="$3"
  local work="$tmp/variant-$version"
  mkdir -p "$work"
  cp -a --reflink=auto "$stage" "$work/cc-offline-kit-linux-x86_64" 2>/dev/null || cp -a "$stage" "$work/cc-offline-kit-linux-x86_64"
  local root="$work/cc-offline-kit-linux-x86_64"
  printf '%s\n' "$version" >"$root/VERSION"
  python3 - "$root/vendor/bundled-tools/kit-global-instructions.md" "$version" <<'PYFIX'
import re
import sys
path, version = sys.argv[1:]
text = open(path, encoding='utf-8').read()
text, count = re.subn(r'kit 版本：`[^`]+`', 'kit 版本：`{}`'.format(version), text, count=1)
if count != 1:
    raise SystemExit('guide version marker not found')
open(path, 'w', encoding='utf-8').write(text)
PYFIX
  if [ "$mode" = bad-adapter ]; then
    python3 - "$root/adapter/launch.sh" <<'PY'
import sys
path = sys.argv[1]
lines = open(path).read().splitlines()
if len(lines) < 2 or lines[1] != 'exit 42':
    lines.insert(1, 'exit 42')
open(path, 'w').write('\n'.join(lines) + '\n')
PY
  fi
  builder/generate-manifest.sh "$root" >/dev/null
  tar -C "$work" --sort=name --owner=0 --group=0 --numeric-owner -czf "$output" "cc-offline-kit-linux-x86_64"
  local hash
  hash=$(sha256sum "$output" | awk '{print $1}')
  printf '%s  %s\n' "$hash" "$(basename "$output")" >"$output.sha256"
}

# Baseline install/configuration. A fake upstream is sufficient: lifecycle health
# checks validate the local adapter process, not upstream inference quality.
"$stage/scripts/install.sh" --user >/dev/null
printf 'fake-key-for-lifecycle\n' >"$tmp/upstream.key"
chmod 600 "$tmp/upstream.key"
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/configure.sh" --non-interactive \
  --api-base http://127.0.0.1:9/v1 \
  --model lifecycle-model \
  --api-key-file "$tmp/upstream.key" \
  --adapter-port 4310 >/dev/null
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/start.sh" >/dev/null
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/status.sh" >/dev/null

make_variant 1.3.0 good "$tmp/cc-offline-kit-1.3.0.tar.gz"

# A mismatched sidecar digest must reject the archive before any release is created.
cp "$tmp/cc-offline-kit-1.3.0.tar.gz" "$tmp/cc-offline-kit-1.3.0-mismatch.tar.gz"
printf '0000000000000000000000000000000000000000000000000000000000000000  cc-offline-kit-1.3.0-mismatch.tar.gz
' >"$tmp/cc-offline-kit-1.3.0-mismatch.tar.gz.sha256"
set +e
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/upgrade.sh" "$tmp/cc-offline-kit-1.3.0-mismatch.tar.gz" >"$tmp/upgrade-mismatch.out" 2>"$tmp/upgrade-mismatch.err"
mismatch_code=$?
set -e
[ "$mismatch_code" -ne 0 ]
grep -q 'archive checksum mismatch' "$tmp/upgrade-mismatch.err"
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT/releases/1.3.0" ]

"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/upgrade.sh" "$tmp/cc-offline-kit-1.3.0.tar.gz" >"$tmp/upgrade-good.out"
current=$(readlink -f "$CC_OFFLINE_PROGRAM_ROOT/current")
case "$current" in */releases/1.3.0) ;; *) echo "upgrade did not switch current: $current" >&2; exit 1 ;; esac
[ -f "$CC_OFFLINE_CONFIG_HOME/config.env" ]
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/status.sh" >/dev/null

grep -q 'upgraded to 1.3.0' "$tmp/upgrade-good.out"
grep -q 'kit 版本：`1.3.0`' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"

make_variant 1.4.0 bad-adapter "$tmp/cc-offline-kit-1.4.0-bad.tar.gz"
set +e
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/upgrade.sh" "$tmp/cc-offline-kit-1.4.0-bad.tar.gz" >"$tmp/upgrade-bad.out" 2>"$tmp/upgrade-bad.err"
bad_code=$?
set -e
[ "$bad_code" -ne 0 ]
current_after=$(readlink -f "$CC_OFFLINE_PROGRAM_ROOT/current")
case "$current_after" in */releases/1.3.0) ;; *) echo "rollback did not restore 1.3.0: $current_after" >&2; exit 1 ;; esac
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT/releases/1.4.0" ]
find "$CC_OFFLINE_STATE_HOME/backups" -maxdepth 1 -type d -name 'failed-1.4.0-*' | grep -q .
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/status.sh" >/dev/null
grep -q 'kit 版本：`1.3.0`' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"
if grep -q 'kit 版本：`1.4.0`' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"; then echo 'rollback left failed-version guidance' >&2; exit 1; fi

# Deleting configuration requires a second explicit confirmation flag.
set +e
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/uninstall.sh" --yes --purge-config >"$tmp/uninstall-denied.out" 2>"$tmp/uninstall-denied.err"
denied_code=$?
set -e
[ "$denied_code" -ne 0 ]
[ -d "$CC_OFFLINE_PROGRAM_ROOT" ]
[ -d "$CC_OFFLINE_CONFIG_HOME" ]

"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/uninstall.sh" --yes >"$tmp/uninstall.out"
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT" ]
[ -d "$CC_OFFLINE_CONFIG_HOME" ]
[ -d "$CC_OFFLINE_STATE_HOME" ]
[ ! -e "$CC_OFFLINE_BIN_DIR/cc" ]

printf 'upgrade/rollback/uninstall lifecycle test passed\n'

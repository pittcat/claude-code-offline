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
  if [ "$mode" = drop-zg ]; then
    rm -f "$root/bin/zg"
    rm -rf "$root/vendor/zvec-grep"
    grep -v '^zg$' "$root/vendor/bundled-tools/cli-tools.txt" >"$root/cli-tools.tmp" || true
    mv "$root/cli-tools.tmp" "$root/vendor/bundled-tools/cli-tools.txt"
  fi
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

base_version=$(cat "$stage/VERSION")
good_version=$(python3 -c 'import sys; v=sys.argv[1].split("."); v[-1]=str(int(v[-1])+1); print(".".join(v))' "$base_version")
nozg_version=$(python3 -c 'import sys; v=sys.argv[1].split("."); v[-1]=str(int(v[-1])+2); print(".".join(v))' "$base_version")
bad_version=$(python3 -c 'import sys; v=sys.argv[1].split("."); v[-1]=str(int(v[-1])+3); print(".".join(v))' "$base_version")

make_variant "$good_version" good "$tmp/cc-offline-kit-$good_version.tar.gz"

# A mismatched sidecar digest must reject the archive before any release is created.
cp "$tmp/cc-offline-kit-$good_version.tar.gz" "$tmp/cc-offline-kit-$good_version-mismatch.tar.gz"
printf '0000000000000000000000000000000000000000000000000000000000000000  cc-offline-kit-%s-mismatch.tar.gz\n' "$good_version" >"$tmp/cc-offline-kit-$good_version-mismatch.tar.gz.sha256"
set +e
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/upgrade.sh" "$tmp/cc-offline-kit-$good_version-mismatch.tar.gz" >"$tmp/upgrade-mismatch.out" 2>"$tmp/upgrade-mismatch.err"
mismatch_code=$?
set -e
[ "$mismatch_code" -ne 0 ]
grep -q 'archive checksum mismatch' "$tmp/upgrade-mismatch.err"
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT/releases/$good_version" ]

rm -f "$CC_OFFLINE_BIN_DIR/cc-kit-zg" "$CC_OFFLINE_BIN_DIR/zg"
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/upgrade.sh" "$tmp/cc-offline-kit-$good_version.tar.gz" >"$tmp/upgrade-good.out"
[ -L "$CC_OFFLINE_BIN_DIR/cc-kit-zg" ]
[ "$("$CC_OFFLINE_BIN_DIR/cc-kit-zg" --version | head -n1)" = '0.3.1' ]
if [ -L "$CC_OFFLINE_BIN_DIR/zg" ]; then [ "$("$CC_OFFLINE_BIN_DIR/zg" --version | head -n1)" = '0.3.1' ]; fi
current=$(readlink -f "$CC_OFFLINE_PROGRAM_ROOT/current")
case "$current" in */releases/"$good_version") ;; *) echo "upgrade did not switch current: $current" >&2; exit 1 ;; esac
[ -f "$CC_OFFLINE_CONFIG_HOME/config.env" ]
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/status.sh" >/dev/null

grep -q "upgraded to $good_version" "$tmp/upgrade-good.out"
grep -q "kit 版本：\`$good_version\`" "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"

# A release that drops zvec-grep must garbage-collect its command-directory
# links on upgrade while keeping the tools it still ships.
make_variant "$nozg_version" drop-zg "$tmp/cc-offline-kit-$nozg_version.tar.gz"
[ -L "$CC_OFFLINE_BIN_DIR/cc-kit-zg" ]
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/upgrade.sh" "$tmp/cc-offline-kit-$nozg_version.tar.gz" >"$tmp/upgrade-nozg.out"
current=$(readlink -f "$CC_OFFLINE_PROGRAM_ROOT/current")
case "$current" in */releases/"$nozg_version") ;; *) echo "drop-zg upgrade did not switch current: $current" >&2; exit 1 ;; esac
[ ! -e "$CC_OFFLINE_BIN_DIR/cc-kit-zg" ]
if [ -L "$CC_OFFLINE_BIN_DIR/zg" ]; then echo 'zg short link survived zvec-grep removal' >&2; exit 1; fi
[ -L "$CC_OFFLINE_BIN_DIR/cc-kit-rg" ]
"$CC_OFFLINE_BIN_DIR/cc-kit-rg" --version | head -n1 | grep -q '^ripgrep '
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/status.sh" >/dev/null
grep -q "kit 版本：\`$nozg_version\`" "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"

make_variant "$bad_version" bad-adapter "$tmp/cc-offline-kit-$bad_version-bad.tar.gz"
set +e
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/upgrade.sh" "$tmp/cc-offline-kit-$bad_version-bad.tar.gz" >"$tmp/upgrade-bad.out" 2>"$tmp/upgrade-bad.err"
bad_code=$?
set -e
[ "$bad_code" -ne 0 ]
current_after=$(readlink -f "$CC_OFFLINE_PROGRAM_ROOT/current")
case "$current_after" in */releases/"$nozg_version") ;; *) echo "rollback did not restore the upgraded release: $current_after" >&2; exit 1 ;; esac
[ ! -e "$CC_OFFLINE_BIN_DIR/cc-kit-zg" ]
[ -L "$CC_OFFLINE_BIN_DIR/cc-kit-rg" ]
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT/releases/$bad_version" ]
find "$CC_OFFLINE_STATE_HOME/backups" -maxdepth 1 -type d -name "failed-$bad_version-*" | grep -q .
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/status.sh" >/dev/null
grep -q "kit 版本：\`$nozg_version\`" "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"
if grep -q "kit 版本：\`$bad_version\`" "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"; then echo 'rollback left failed-version guidance' >&2; exit 1; fi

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
[ ! -e "$CC_OFFLINE_BIN_DIR/cc-kit-rg" ]
if [ -L "$CC_OFFLINE_BIN_DIR/rg" ]; then echo 'rg short link survived uninstall' >&2; exit 1; fi

printf 'upgrade/rollback/uninstall lifecycle test passed\n'

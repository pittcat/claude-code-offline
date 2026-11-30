#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="build/stage/cc-offline-kit-linux-x86_64"
[ -f "$stage/manifest.json" ] || { echo "missing staged package; run make build" >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-install-failures.XXXXXX)
printf 'install-failure-workdir=%s\n' "$tmp"

# 1. Any package content tampering must fail checksum verification before install.
mkdir -p "$tmp/corrupt"
cp -al "$stage" "$tmp/corrupt/pkg" 2>/dev/null || cp -a "$stage" "$tmp/corrupt/pkg"
rm -f "$tmp/corrupt/pkg/README.txt"
printf 'tampered\n' >"$tmp/corrupt/pkg/README.txt"
export CC_OFFLINE_PROGRAM_ROOT="$tmp/corrupt-program"
export CC_OFFLINE_CONFIG_HOME="$tmp/corrupt-config"
export CC_OFFLINE_STATE_HOME="$tmp/corrupt-state"
export CC_OFFLINE_BIN_DIR="$tmp/corrupt-bin"
set +e
"$tmp/corrupt/pkg/scripts/install.sh" --user >"$tmp/corrupt.out" 2>"$tmp/corrupt.err"
corrupt_code=$?
set -e
[ "$corrupt_code" -ne 0 ]
grep -q 'checksum' "$tmp/corrupt.err"
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT/releases" ]

# 2. Disk-space precheck must fail before creating a half-installed release.
export CC_OFFLINE_PROGRAM_ROOT="$tmp/disk-program"
export CC_OFFLINE_CONFIG_HOME="$tmp/disk-config"
export CC_OFFLINE_STATE_HOME="$tmp/disk-state"
export CC_OFFLINE_BIN_DIR="$tmp/disk-bin"
set +e
"$stage/scripts/install.sh" --user --min-disk-mb 999999999 >"$tmp/disk.out" 2>"$tmp/disk.err"
disk_code=$?
set -e
[ "$disk_code" -ne 0 ]
grep -q 'insufficient disk space' "$tmp/disk.err"
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT/releases" ]

# 3. A conflicting non-symlink launcher must be rejected before copying the release.
mkdir -p "$tmp/conflict-bin"
printf 'user-owned\n' >"$tmp/conflict-bin/cc"
export CC_OFFLINE_PROGRAM_ROOT="$tmp/conflict-program"
export CC_OFFLINE_CONFIG_HOME="$tmp/conflict-config"
export CC_OFFLINE_STATE_HOME="$tmp/conflict-state"
export CC_OFFLINE_BIN_DIR="$tmp/conflict-bin"
set +e
"$stage/scripts/install.sh" --user >"$tmp/conflict.out" 2>"$tmp/conflict.err"
conflict_code=$?
set -e
[ "$conflict_code" -ne 0 ]
grep -q 'exists and is not a symlink' "$tmp/conflict.err"
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT/releases" ]

printf 'install failure-mode tests passed\n'

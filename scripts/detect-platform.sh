#!/usr/bin/env bash
set -euo pipefail
os_id=$(. /etc/os-release 2>/dev/null && printf '%s' "${ID:-unknown}" || printf unknown)
os_version=$(. /etc/os-release 2>/dev/null && printf '%s' "${VERSION_ID:-0}" || printf 0)
arch=$(uname -m)
glibc=$(ldd --version 2>/dev/null | sed -n '1s/.* \([0-9][0-9.]*\)$/\1/p' | head -n1)
printf 'os=%s version=%s arch=%s glibc=%s kernel=%s\n' "$os_id" "$os_version" "$arch" "${glibc:-unknown}" "$(uname -srmo)"
fail=0
[ "$os_id" = ubuntu ] || { echo 'unsupported OS: Ubuntu required' >&2; fail=1; }
[ "$arch" = x86_64 ] || { echo 'unsupported CPU architecture: x86_64 required' >&2; fail=1; }
version_at_least() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" = "$2" ]; }
version_at_least "$os_version" 20.04 || { echo 'unsupported Ubuntu version: 20.04 or newer required' >&2; fail=1; }
version_at_least "${glibc:-0}" 2.31 || { echo 'unsupported glibc: 2.31 or newer required' >&2; fail=1; }
exit "$fail"

#!/usr/bin/env bash
set -euo pipefail
os_id=$(. /etc/os-release 2>/dev/null && printf '%s' "${ID:-unknown}" || printf unknown)
os_version=$(. /etc/os-release 2>/dev/null && printf '%s' "${VERSION_ID:-unknown}" || printf unknown)
arch=$(uname -m)
glibc=$(ldd --version 2>/dev/null | sed -n '1s/.* \([0-9][0-9.]*\)$/\1/p' | head -n1)
printf 'os=%s version=%s arch=%s glibc=%s kernel=%s\n' "$os_id" "$os_version" "$arch" "${glibc:-unknown}" "$(uname -srmo)"
[ "$os_id" = ubuntu ] || exit 1
[ "$arch" = x86_64 ] || exit 1

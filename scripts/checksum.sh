#!/usr/bin/env bash
set -euo pipefail
cmd="${1:-}"
root="${2:-}"
case "$cmd" in
  verify)
    [ -d "$root" ] || { echo "directory missing: $root" >&2; exit 2; }
    [ -f "$root/SHA256SUMS" ] || { echo "SHA256SUMS missing in $root" >&2; exit 2; }
    (cd "$root" && sha256sum --check --quiet SHA256SUMS)
    ;;
  *) echo 'usage: checksum.sh verify <package-root>' >&2; exit 2 ;;
esac

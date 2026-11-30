#!/usr/bin/env bash
set -euo pipefail
src="${1:-}"
dest_dir="${2:-}"
[ -d "$src" ] || { echo "backup source missing: $src" >&2; exit 2; }
[ -n "$dest_dir" ] || { echo 'usage: backup.sh <source-dir> <backup-dir>' >&2; exit 2; }
mkdir -p "$dest_dir"
out="$dest_dir/backup-$(date +%Y%m%d%H%M%S).tar.gz"
tar -C "$(dirname "$src")" -czf "$out" "$(basename "$src")"
printf '%s\n' "$out"

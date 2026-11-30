#!/usr/bin/env bash
set -euo pipefail
missing=''
for cmd in bash sh tar sha256sum curl sed awk grep find stat cut tr; do
  command -v "$cmd" >/dev/null 2>&1 || missing="$missing $cmd"
done
if [ -n "$missing" ]; then
  printf 'missing commands:%s\n' "$missing" >&2
  exit 1
fi
printf 'required commands present\n'

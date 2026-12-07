#!/usr/bin/env bash
set -euo pipefail

self_path=$(readlink -f "${BASH_SOURCE[0]}")
bin_dir=$(cd -- "$(dirname -- "$self_path")" && pwd)
release_root=$(cd -- "$bin_dir/.." && pwd)

export PYTHONDONTWRITEBYTECODE=1
export PYTHONPATH="$release_root/vendor/ssh-mcp${PYTHONPATH:+:$PYTHONPATH}"
exec "$release_root/runtime/python/bin/python3" -m ssh_mcp "$@"

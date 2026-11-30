#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
"$script_dir/stop.sh" >/dev/null 2>&1 || true
exec "$script_dir/start.sh"

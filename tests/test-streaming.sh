#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
PYTHON_BIN="${CC_PYTHON:-python3}"
exec "$PYTHON_BIN" tests/probe_upstream.py --mode streaming "$@"

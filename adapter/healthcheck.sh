#!/usr/bin/env bash
set -euo pipefail

host="${1:-${ADAPTER_HOST:-127.0.0.1}}"
port="${2:-${ADAPTER_PORT:-4000}}"
timeout="${3:-5}"

curl -fsS --noproxy '*' --connect-timeout 2 --max-time "$timeout" \
    "http://$host:$port/health/liveliness" >/dev/null

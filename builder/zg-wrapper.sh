#!/usr/bin/env bash
set -euo pipefail

self_path=$(readlink -f "${BASH_SOURCE[0]}")
bin_dir=$(cd -- "$(dirname -- "$self_path")" && pwd)
release_root=$(cd -- "$bin_dir/.." && pwd)
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"

if [ -z "${ZVEC_GREP_MODEL_CACHE:-}" ]; then
  export ZVEC_GREP_MODEL_CACHE="$config_home/zvec-grep-model-cache"
fi
if [ -z "${ZVEC_GREP_EMBEDDING:-}" ]; then
  export ZVEC_GREP_EMBEDDING="local/potion-code-16m-v2"
fi
if [ -z "${ZVEC_GREP_MODE:-}" ]; then
  export ZVEC_GREP_MODE="direct"
fi
if [ -z "${ZVEC_GREP_DEVICE:-}" ]; then
  export ZVEC_GREP_DEVICE="cpu"
fi

exec "$release_root/vendor/zvec-grep/bin/zg" "$@"

#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
program_root=$(cd -- "$script_dir/.." && pwd)
state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"
config_file="${1:-${CC_OFFLINE_ADAPTER_CONFIG:-$HOME/.config/cc-offline-kit/adapter.yaml}}"

if [ ! -f "$config_file" ]; then
    echo "adapter config not found: $config_file" >&2
    exit 2
fi

python_bin="$program_root/runtime/python/bin/python3"
wheelhouse="$program_root/runtime/wheelhouse"
requirements="$program_root/runtime/adapter/requirements-lock.txt"
[ -x "$python_bin" ] || { echo "bundled Python missing: $python_bin" >&2; exit 2; }
[ -d "$wheelhouse" ] || { echo "wheelhouse missing: $wheelhouse" >&2; exit 2; }
[ -f "$requirements" ] || { echo "requirements lock missing: $requirements" >&2; exit 2; }

venv="$state_home/adapter-venv"
marker="$venv/.cc-offline-kit-requirements.sha256"
mkdir -p "$state_home"
requirements_hash=$(sha256sum "$requirements" | awk '{print $1}')

if [ ! -x "$venv/bin/python" ]; then
    mkdir -p "$venv"
    "$python_bin" -m venv --clear "$venv"
fi

if [ ! -x "$venv/bin/pip" ]; then
    "$venv/bin/python" -m ensurepip --upgrade
fi

if [ ! -f "$marker" ] || [ "$(cat "$marker" 2>/dev/null || true)" != "$requirements_hash" ] || [ ! -x "$venv/bin/litellm" ]; then
    "$venv/bin/python" -m pip install --no-index --find-links "$wheelhouse" -r "$requirements"
    "$venv/bin/python" -m pip check
    printf '%s\n' "$requirements_hash" >"$marker"
fi

adapter_host="${ADAPTER_HOST:-127.0.0.1}"
export NO_PROXY="127.0.0.1,localhost${NO_PROXY:+,$NO_PROXY}"
export no_proxy="$NO_PROXY"

exec "$venv/bin/litellm" --config "$config_file" --host "$adapter_host" --port "${ADAPTER_PORT:-4000}"

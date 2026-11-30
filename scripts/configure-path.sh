#!/usr/bin/env bash
set -euo pipefail
bin_dir="${CC_OFFLINE_BIN_DIR:-$HOME/.local/bin}"
case ":$PATH:" in
  *":$bin_dir:"*) printf 'PATH contains %s\n' "$bin_dir" ;;
  *) printf 'Add this to your shell profile:\nexport PATH="%s:$PATH"\n' "$bin_dir"; exit 1 ;;
esac

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0
if rg -n 'pip(3)? install(?!.*--no-index)' installer adapter scripts --pcre2 2>/dev/null; then
  printf 'FAIL: installer-side pip install without --no-index\n' >&2
  fail=1
else
  printf 'ok: installer-side pip installs are offline-only\n'
fi
if rg -n '\bnpm\b|\byarn\b|\bpnpm\b' installer adapter scripts 2>/dev/null; then
  printf 'FAIL: installer-side Node package manager reference\n' >&2
  fail=1
else
  printf 'ok: no npm/yarn/pnpm install path in installer\n'
fi
check_file=builder/pins.env
if [ -f "$check_file" ]; then
  . "$check_file"
  printf 'ok: pins present claude=%s python=%s litellm=%s\n' "${CLAUDE_CODE_VERSION:-?}" "${PYTHON_VERSION:-?}" "${LITELLM_VERSION:-?}"
else
  printf 'FAIL: missing builder/pins.env\n' >&2
  fail=1
fi
exit "$fail"

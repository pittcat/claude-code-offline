#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0
check() {
  if "$@"; then printf 'ok: %s\n' "$*"; else printf 'FAIL: %s\n' "$*" >&2; fail=1; fi
}

check test -x installer/configure.sh
check bash -n installer/configure.sh
check rg -q -- '--api-key-file' installer/configure.sh
check rg -q 'chmod 600' installer/configure.sh
check rg -q 'UPSTREAM_API_BASE' config/env.example
check rg -q 'UPSTREAM_MODEL' config/env.example
check rg -q 'ANTHROPIC_BASE_URL' config/settings.json.example
check rg -q 'model_name: kit-model' adapter/config.yaml.template
if rg -q 'model_name: claude-' adapter/config.yaml.template; then
  printf 'FAIL: gateway alias must not use claude- prefix (CLAUDE_CODE_MAX_CONTEXT_TOKENS requires v2.1.324+ for those)
' >&2
  fail=1
else
  printf 'ok: gateway alias has no claude- prefix
'
fi
if rg -n 'UPSTREAM_API_KEY=sk-' config installer adapter scripts tests --glob '!fixtures/**' --glob '!tests/test-config.sh' >/tmp/cc-kit-config-secret.out 2>/dev/null; then
  printf 'FAIL: literal upstream key in config or scripts\n' >&2
  cat /tmp/cc-kit-config-secret.out >&2
  fail=1
else
  printf 'ok: no literal upstream key in config or scripts\n'
fi
exit "$fail"

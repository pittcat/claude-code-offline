#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0
check() {
  if "$@"; then
    printf 'ok: %s\n' "$*"
  else
    printf 'FAIL: %s\n' "$*" >&2
    fail=1
  fi
}

check test -f builder/pins.env
check test -x builder/build.sh
check test -x builder/check-build-host.sh
check test -x builder/fetch-claude.sh
check test -x builder/fetch-python-runtime.sh
check test -x builder/prepare-wheelhouse.sh
check test -x builder/fetch-bundled-tools.sh
check test -x builder/generate-tool-guide.py
check test -x builder/verify-artifacts.sh
check test -x builder/generate-manifest.sh
check test -x builder/package.sh
check test -x adapter/launch.sh
check test -x adapter/healthcheck.sh
check test -f adapter/config.yaml.template
check test -f adapter/requirements-lock.txt

while IFS= read -r script; do
  check bash -n "$script"
done < <(find builder installer adapter scripts tests -type f -name '*.sh' -print 2>/dev/null | sort)

if python3 -m py_compile installer/configure_probe.py 2>/dev/null; then
  printf 'ok: configure_probe.py compiles
'
else
  printf 'FAIL: configure_probe.py does not compile
' >&2
  fail=1
fi

check rg -q 'CLAUDE_CODE_VERSION=' builder/pins.env
check rg -q 'PYTHON_BUILD_STANDALONE_SHA256=' builder/pins.env
check rg -q 'LITELLM_VERSION=' builder/pins.env
check rg -q 'RIPGREP_SHA256=' builder/pins.env
check rg -q 'COMPOUND_ENGINEERING_SHA256=' builder/pins.env
check rg -q 'EFFECTIVE_HTML_SHA256=' builder/pins.env
check rg -q 'use_chat_completions_url_for_anthropic_messages' adapter/config.yaml.template

if rg -n 'sk-[A-Za-z0-9_-]{8,}' builder installer adapter config scripts tests --glob '!fixtures/**' >/tmp/cc-kit-secret-scan.out 2>/dev/null; then
  printf 'FAIL: possible literal secret in repository\n' >&2
  cat /tmp/cc-kit-secret-scan.out >&2
  fail=1
else
  printf 'ok: no literal sk-* secrets in authored files\n'
fi

exit "$fail"

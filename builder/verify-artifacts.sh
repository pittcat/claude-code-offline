#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/lib-common.sh
. builder/pins.env

claude="build/claude/$CLAUDE_CODE_VERSION/claude"
python_bin="build/python-runtime/python/bin/python3"
wheelhouse="build/wheelhouse"
requirements="adapter/requirements-lock.txt"
bundled_tools="build/bundled-tools/artifacts"
for path in "$claude" "$python_bin" "$wheelhouse" "$requirements" "$bundled_tools/bin/rg" "$bundled_tools/skill-manifest.txt" "$bundled_tools/kit-global-instructions.md"; do
    [ -e "$path" ] || cc_die "missing artifact: $path"
done

claude_version=$("$claude" --version 2>&1 | head -n1)
python_version=$("$python_bin" --version 2>&1)
printf 'claude: %s\npython: %s\n' "$claude_version" "$python_version"
rg_version=$("$bundled_tools/bin/rg" --version 2>&1 | head -n1)
printf 'ripgrep: %s\n' "$rg_version"
skill_count=$(wc -l <"$bundled_tools/skill-manifest.txt" | tr -d ' ')
[ "$skill_count" -eq 46 ] || cc_die "unexpected bundled skill count: $skill_count"
printf 'bundled skills: %s\n' "$skill_count"

venv="build/verify-adapter-venv"
rm -rf "$venv"
"$python_bin" -m venv "$venv"
if [ ! -x "$venv/bin/pip" ]; then
    "$venv/bin/python" -m ensurepip --upgrade
fi
"$venv/bin/python" -m pip install --no-index --find-links "$wheelhouse" -r "$requirements" >/tmp/cc-offline-kit-verify-pip.log 2>&1 || {
    cat /tmp/cc-offline-kit-verify-pip.log >&2
    cc_die 'offline wheelhouse installation failed'
}
"$venv/bin/python" -m pip check
litellm_version=$("$venv/bin/litellm" --version 2>&1 | sed -n 's/.*Current Version = //p' | head -n1)
[ "$litellm_version" = "$LITELLM_VERSION" ] || cc_die "LiteLLM version mismatch: $litellm_version"
printf 'offline adapter venv: litellm %s (%s wheels)\n' "$litellm_version" "$(find "$wheelhouse" -maxdepth 1 -name '*.whl' | wc -l)"

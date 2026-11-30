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
zg_model_cache="$bundled_tools/zvec-grep/model-cache/model2vec/$ZVEC_GREP_MODEL_CACHE_DIR/$ZVEC_GREP_MODEL_REVISION"
for path in "$claude" "$python_bin" "$wheelhouse" "$requirements" \
    "$bundled_tools/bin/rg" "$bundled_tools/bin/zg" "$bundled_tools/zvec-grep/bin/zg" \
    "$zg_model_cache/model.safetensors" "$zg_model_cache/tokenizer/tokenizer.json" \
    "$bundled_tools/skill-manifest.txt" "$bundled_tools/kit-global-instructions.md"; do
    [ -e "$path" ] || cc_die "missing artifact: $path"
done

claude_version=$("$claude" --version 2>&1 | head -n1)
python_version=$("$python_bin" --version 2>&1)
printf 'claude: %s\npython: %s\n' "$claude_version" "$python_version"
rg_version=$("$bundled_tools/bin/rg" --version 2>&1 | head -n1)
printf 'ripgrep: %s\n' "$rg_version"
zg_version=$("$bundled_tools/zvec-grep/bin/zg" --version 2>&1 | head -n1)
[ "$zg_version" = "$ZVEC_GREP_VERSION" ] || cc_die "zvec-grep version mismatch: $zg_version"
printf 'zvec-grep: %s\n' "$zg_version"

# cli-tools.txt is the installer's source of truth for CLI entrypoint links; it
# must list exactly the programs shipped in the bundled-tools bin directory.
[ -f "$bundled_tools/cli-tools.txt" ] || cc_die 'missing artifact: cli-tools.txt'
bin_listing=$(find "$bundled_tools/bin" -mindepth 1 -maxdepth 1 -type f -printf '%f\n' | sort)
listed=$(sort "$bundled_tools/cli-tools.txt")
[ "$bin_listing" = "$listed" ] || cc_die "cli-tools.txt does not match bin contents: bin=($bin_listing) listed=($listed)"
printf 'cli tools: %s\n' "$(paste -sd' ' "$bundled_tools/cli-tools.txt")"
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

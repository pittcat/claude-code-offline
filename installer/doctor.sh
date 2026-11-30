#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd); release_root=$(cd -- "$script_dir/.." && pwd); . "$script_dir/lib-common.sh"
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"; state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"; export_file=''; [ "${1:-}" = '--export' ] && export_file="${2:-}"
fail=0; out=''
check(){ local name="$1"; shift; if "$@" >/dev/null 2>&1; then out+="ok   $name"$'\n'; else out+="FAIL $name"$'\n'; fail=1; fi; }
check platform "$script_dir/detect-platform.sh"; check dependencies "$script_dir/check-dependencies.sh"
if [ -x "$release_root/bin/claude" ]; then out+="ok   claude binary: $("$release_root/bin/claude" --version 2>/dev/null | head -n1)"$'\n'; else out+="FAIL claude binary"$'\n'; fail=1; fi
while IFS= read -r cli_tool; do
  [ -n "$cli_tool" ] || continue
  if [ -x "$release_root/bin/$cli_tool" ]; then out+="ok   bundled CLI $cli_tool: $("$release_root/bin/$cli_tool" --version 2>/dev/null | head -n1)"$'\n'; else out+="FAIL bundled CLI $cli_tool missing: $release_root/bin/$cli_tool"$'\n'; fail=1; fi
done <<EOF
$(cc_kit_cli_tools "$release_root")
EOF
if [ -d "$release_root/vendor/zvec-grep" ]; then
  if [ -f "$release_root/vendor/zvec-grep/model-cache/model2vec/minishlab--potion-code-16M-v2/e9d2a44ca6a05ac6685f3b23709ea57eb7352d5b/model.safetensors" ]; then out+="ok   zvec-grep bundled code model"$'\n'; else out+="FAIL zvec-grep bundled code model"$'\n'; fail=1; fi
fi
claude_config_dir="${CLAUDE_CONFIG_DIR:-$config_home}"
if [ -f "$release_root/vendor/bundled-tools/skill-manifest.txt" ]; then
  expected_skills=$(wc -l <"$release_root/vendor/bundled-tools/skill-manifest.txt" | tr -d ' ')
  actual_skills=0
  [ -d "$claude_config_dir/skills" ] && actual_skills=$(find "$claude_config_dir/skills" -mindepth 2 -maxdepth 2 -name .cc-offline-kit-managed 2>/dev/null | wc -l | tr -d ' ')
  if [ "$actual_skills" = "$expected_skills" ]; then out+="ok   bundled skills synced count=$actual_skills"$'\n'; else out+="FAIL bundled skills synced count=$actual_skills expected=$expected_skills"$'\n'; fail=1; fi
  if [ -f "$claude_config_dir/CLAUDE.md" ] && grep -q 'BEGIN CC-OFFLINE-KIT-TOOLS' "$claude_config_dir/CLAUDE.md"; then out+="ok   global CLAUDE.md kit section"$'\n'; else out+="FAIL global CLAUDE.md kit section missing in $claude_config_dir"$'\n'; fail=1; fi
else out+="FAIL bundled skill manifest missing"$'\n'; fail=1; fi
adapter_version=$(sed -n 's/^litellm==//p' "$release_root/runtime/adapter/requirements-lock.txt" 2>/dev/null | head -n1)
[ -n "$adapter_version" ] && out+="ok   adapter pinned litellm=$adapter_version"$'\n' || { out+="FAIL adapter version pin missing"$'\n'; fail=1; }
if [ -x "$state_home/adapter-venv/bin/litellm" ]; then out+="ok   adapter venv present"$'\n'; else out+="warn adapter venv not created yet"$'\n'; fi
config_file="$config_home/config.env"
if [ -f "$config_file" ]; then
  perm=$(stat -c '%a' "$config_file"); out+="ok   config exists mode=$perm"$'\n'; [ "$perm" = 600 ] || { out+="FAIL config mode must be 600"$'\n'; fail=1; }
  set -a; . "$config_file"; set +a
  for key in UPSTREAM_API_BASE UPSTREAM_API_KEY UPSTREAM_MODEL ADAPTER_HOST ADAPTER_PORT LOCAL_ADAPTER_KEY; do eval "value=\${$key:-}"; [ -n "$value" ] || { out+="FAIL missing $key"$'\n'; fail=1; }; done
  if "$release_root/adapter/healthcheck.sh" "$ADAPTER_HOST" "$ADAPTER_PORT" 3 >/dev/null 2>&1; then out+="ok   adapter healthy"$'\n'; else out+="FAIL adapter not healthy"$'\n'; fail=1; fi
  models_file=$(mktemp)
  if curl -fsS --connect-timeout 5 --max-time 15 -H "Authorization: Bearer $UPSTREAM_API_KEY" "$UPSTREAM_API_BASE/models" >"$models_file" 2>/dev/null; then grep -q "\"$UPSTREAM_MODEL\"" "$models_file" && out+="ok   upstream auth and model"$'\n' || { out+="FAIL upstream model not listed"$'\n'; fail=1; }; else out+="FAIL upstream API unreachable or auth invalid"$'\n'; fail=1; fi
  rm -f "$models_file"
else out+="FAIL config missing: $config_file"$'\n'; fail=1; fi
[ -n "$export_file" ] && printf '%s' "$out" | "$script_dir/redact-secrets.sh" >"$export_file"
printf '%s' "$out"; exit "$fail"

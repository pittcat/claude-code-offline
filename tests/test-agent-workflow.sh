#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

usage() {
  cat <<'USAGE'
usage: tests/test-agent-workflow.sh [--adapter-base URL] [--local-key KEY] [--claude-bin PATH]

Runs the real Claude Code tool-use workflow against a copied C fixture. The copy,
not the repository fixture, is modified. If adapter arguments are omitted, the
installed user configuration under CC_OFFLINE_CONFIG_HOME or ~/.config/cc-offline-kit
is used.
USAGE
}

adapter_base="${ADAPTER_BASE_URL:-}"
local_key="${LOCAL_ADAPTER_KEY:-}"
claude_bin="${CLAUDE_BIN:-}"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --adapter-base) adapter_base="$2"; shift 2 ;;
    --local-key) local_key="$2"; shift 2 ;;
    --claude-bin) claude_bin="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown argument: $1" >&2; usage >&2; exit 2 ;;
  esac
done

config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"
program_root="${CC_OFFLINE_PROGRAM_ROOT:-$HOME/.local/opt/cc-offline-kit}"
if [ -z "$adapter_base" ] || [ -z "$local_key" ]; then
  if [ -f "$config_home/config.env" ]; then
    set -a; . "$config_home/config.env"; set +a
    adapter_base="${adapter_base:-http://${ADAPTER_HOST:-127.0.0.1}:${ADAPTER_PORT:-4000}}"
    local_key="${local_key:-${LOCAL_ADAPTER_KEY:-}}"
  fi
fi
if [ -z "$claude_bin" ]; then
  claude_bin="$program_root/current/bin/claude"
fi
[ -n "$adapter_base" ] || { echo 'missing adapter base' >&2; exit 2; }
[ -n "$local_key" ] || { echo 'missing local adapter key' >&2; exit 2; }
[ -x "$claude_bin" ] || { echo "claude binary not executable: $claude_bin" >&2; exit 2; }

work=$(mktemp -d /tmp/cc-agent-workflow.XXXXXX)
cp -a tests/fixtures/agent-test-project/. "$work/"
printf 'agent-workflow-workdir=%s\n' "$work"

set +e
(cd "$work" && ./run_tests.sh) >"$work/initial-test.out" 2>&1
initial_code=$?
set -e
if [ "$initial_code" -eq 0 ]; then
  echo 'fixture unexpectedly starts green; cannot prove agent repair' >&2
  exit 1
fi

prompt='Read this small C project, locate the parser bug, modify the source code, run ./run_tests.sh, and iterate until the tests pass. Keep the change minimal. At the end summarize the exact files changed and the final test result.'
set +e
(
  cd "$work" && env -u ANTHROPIC_API_KEY \
    ANTHROPIC_BASE_URL="$adapter_base" \
    ANTHROPIC_AUTH_TOKEN="$local_key" \
    ANTHROPIC_MODEL=claude-code \
    CLAUDE_CONFIG_DIR="$work/claude-config" \
    DISABLE_TELEMETRY=1 DISABLE_ERROR_REPORTING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
    NO_PROXY="127.0.0.1,localhost${NO_PROXY:+,$NO_PROXY}" \
    no_proxy="127.0.0.1,localhost${no_proxy:+,$no_proxy}" \
    "$claude_bin" -p "$prompt" \
      --output-format stream-json \
      --verbose \
      --safe-mode \
      --dangerously-skip-permissions \
      --permission-mode bypassPermissions
) >"$work/claude-stream.jsonl" 2>"$work/claude-stderr.log"
claude_code=$?
set -e

python3 - "$work/claude-stream.jsonl" <<'PY'
import json, sys
path = sys.argv[1]
tools = []
result = None
for line in open(path, errors='replace'):
    try:
        obj = json.loads(line)
    except Exception:
        continue
    if obj.get('type') == 'assistant':
        for block in (obj.get('message') or {}).get('content') or []:
            if block.get('type') == 'tool_use':
                tools.append(block.get('name'))
    elif obj.get('type') == 'result':
        result = obj
if result is None:
    print('missing result event in Claude stream', file=sys.stderr)
    sys.exit(1)
if result.get('is_error'):
    print('Claude result is_error=true', file=sys.stderr)
    sys.exit(1)
if 'Edit' not in tools and 'Write' not in tools:
    print('no edit/write tool use observed', file=sys.stderr)
    sys.exit(1)
if 'Bash' not in tools:
    print('no bash tool use observed', file=sys.stderr)
    sys.exit(1)
print('tool evidence: ' + ','.join(tools))
PY

(cd "$work" && ./run_tests.sh) >"$work/final-test.out" 2>&1
rg -q 'all parser tests passed' "$work/final-test.out"
printf 'claude_exit=%s final_test=passed stream=%s\n' "$claude_code" "$work/claude-stream.jsonl"

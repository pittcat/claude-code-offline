#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="build/stage/cc-offline-kit-linux-x86_64"
[ -x "$stage/scripts/configure.sh" ] || { echo "missing staged configure.sh; run make build" >&2; exit 2; }
[ -f "$stage/scripts/configure_probe.py" ] || { echo "missing staged configure_probe.py; run make build" >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-config-menu.XXXXXX)
printf 'config-menu-test-workdir=%s\n' "$tmp"
export CC_OFFLINE_CONFIG_HOME="$tmp/config"
mkdir -p "$CC_OFFLINE_CONFIG_HOME"

cat >"$tmp/mock_models.py" <<'PY'
import json
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def do_GET(self):
        if self.path.startswith('/v1/models'):
            body = json.dumps({'object':'list','data':[
                {'id':'alpha-model','object':'model','created':0,'owned_by':'mock'},
                {'id':'beta-model','object':'model','created':0,'owned_by':'mock','max_input_tokens':131072},
                {'id':'gamma-model','object':'model','created':0,'owned_by':'mock','model_info':{'max_input_tokens':262144}},
            ]}).encode()
        else:
            body = b'{}'
        self.send_response(200)
        self.send_header('content-type','application/json')
        self.send_header('content-length',str(len(body)))
        self.end_headers()
        self.wfile.write(body)

server = HTTPServer(('127.0.0.1', 0), Handler)
print(server.server_port, flush=True)
threading.Thread(target=server.serve_forever, daemon=True).start()
while True:
    time.sleep(1)
PY

python3 -u "$tmp/mock_models.py" >"$tmp/mock.out" 2>"$tmp/mock.err" &
mock_pid=$!
trap 'kill "$mock_pid" 2>/dev/null || true' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$tmp/mock.out" ] && break; sleep 0.2; done
port=$(head -n1 "$tmp/mock.out")
printf '%s' "$port" | grep -Eq '^[0-9]+$'
base="http://127.0.0.1:$port/v1"

run_configure() {
  local name="$1" input="$2"; shift 2
  rm -rf "$CC_OFFLINE_CONFIG_HOME"; mkdir -p "$CC_OFFLINE_CONFIG_HOME"
  printf '%b' "$input" | "$stage/scripts/configure.sh" "$@" >"$tmp/$name.out" 2>"$tmp/$name.err"
}

# 1. menu selection with probed context metadata: select beta-model, accept probed default.
run_configure probed 'test-key\n2\n\n' --api-base "$base"
grep -q '^UPSTREAM_MODEL=beta-model$' "$CC_OFFLINE_CONFIG_HOME/config.env"
python3 - "$CC_OFFLINE_CONFIG_HOME/settings.json" <<'PY'
import json, sys
cfg = json.load(open(sys.argv[1]))
env = cfg['env']
assert env.get('CLAUDE_CODE_MAX_CONTEXT_TOKENS') == '131072', env
assert env.get('ANTHROPIC_MODEL') == 'kit-model', env
assert not env['ANTHROPIC_MODEL'].startswith('claude-'), 'gateway alias must not use claude- prefix (CLAUDE_CODE_MAX_CONTEXT_TOKENS requires v2.1.324+ for those)'
assert cfg.get('permissions', {}).get('defaultMode') == 'bypassPermissions', cfg
PY

# 2. select a model without metadata and type a custom window.
run_configure custom 'test-key\n1\n128000\n' --api-base "$base"
grep -q '^UPSTREAM_MODEL=alpha-model$' "$CC_OFFLINE_CONFIG_HOME/config.env"
python3 - "$CC_OFFLINE_CONFIG_HOME/settings.json" <<'PY'
import json, sys
env = json.load(open(sys.argv[1]))['env']
assert env.get('CLAUDE_CODE_MAX_CONTEXT_TOKENS') == '128000', env
PY

# 3a. nested model_info metadata is probed too (gamma-model).
run_configure nested 'test-key\n3\n\n' --api-base "$base"
grep -q '^UPSTREAM_MODEL=gamma-model$' "$CC_OFFLINE_CONFIG_HOME/config.env"
python3 - "$CC_OFFLINE_CONFIG_HOME/settings.json" <<'PY'
import json, sys
env = json.load(open(sys.argv[1]))['env']
assert env.get('CLAUDE_CODE_MAX_CONTEXT_TOKENS') == '262144', env
PY

# 3b. typing a custom model id also works; empty window answer writes no correction.
run_configure customid 'test-key\nsome-other-model\n\n' --api-base "$base"
grep -q '^UPSTREAM_MODEL=some-other-model$' "$CC_OFFLINE_CONFIG_HOME/config.env"
python3 - "$CC_OFFLINE_CONFIG_HOME/settings.json" <<'PY'
import json, sys
env = json.load(open(sys.argv[1]))['env']
assert 'CLAUDE_CODE_MAX_CONTEXT_TOKENS' not in env, env
PY

# 4. probe failure falls back to manual entry.
run_configure unreachable 'test-key\nmanual-model\n\n' --api-base http://127.0.0.1:9/v1
grep -q '^UPSTREAM_MODEL=manual-model$' "$CC_OFFLINE_CONFIG_HOME/config.env"
grep -q 'probe failed' "$tmp/unreachable.err"

# 5. non-interactive mode with explicit flags, including --context-tokens.
rm -rf "$CC_OFFLINE_CONFIG_HOME"; mkdir -p "$CC_OFFLINE_CONFIG_HOME"
printf 'test-key\n' >"$tmp/key"; chmod 600 "$tmp/key"
"$stage/scripts/configure.sh" --non-interactive \
  --api-base "$base" --model beta-model \
  --api-key-file "$tmp/key" --context-tokens 256000 --adapter-port 4398 >/dev/null
python3 - "$CC_OFFLINE_CONFIG_HOME/settings.json" <<'PY'
import json, sys
env = json.load(open(sys.argv[1]))['env']
assert env.get('CLAUDE_CODE_MAX_CONTEXT_TOKENS') == '256000', env
PY

# 6. invalid --context-tokens is rejected.
set +e
"$stage/scripts/configure.sh" --non-interactive \
  --api-base "$base" --model beta-model \
  --api-key-file "$tmp/key" --context-tokens abc --adapter-port 4398 >/dev/null 2>"$tmp/badtokens.err"
bad_code=$?
set -e
[ "$bad_code" -ne 0 ]
grep -q 'invalid --context-tokens' "$tmp/badtokens.err"

printf 'interactive configure menu tests passed\n'

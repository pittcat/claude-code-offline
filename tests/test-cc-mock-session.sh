#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="build/stage/cc-offline-kit-linux-x86_64"
repo_root=$(pwd)
[ -f "$stage/manifest.json" ] || { echo "missing staged package; run make build" >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-mock-session.XXXXXX)
printf 'cc-mock-session-workdir=%s\n' "$tmp"
export CC_OFFLINE_PROGRAM_ROOT="$tmp/program"
export CC_OFFLINE_CONFIG_HOME="$tmp/config"
export CC_OFFLINE_STATE_HOME="$tmp/state"
export CC_OFFLINE_BIN_DIR="$tmp/bin"
mkdir -p "$CC_OFFLINE_BIN_DIR" "$CC_OFFLINE_CONFIG_HOME" "$tmp/work" "$tmp/home"
cat >"$CC_OFFLINE_CONFIG_HOME/CLAUDE.md" <<'EOF'
# 个人指令

UNIQUE-CC-MOCK-GLOBAL-MARKER-64d2aa
EOF

cat >"$tmp/mock_openai.py" <<'PY'
import json
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

capture = sys.argv[1]

def record(handler, body=b''):
    with open(capture, 'ab') as fh:
        fh.write(('---%s %s---\n' % (handler.command, handler.path)).encode())
        fh.write(body)
        fh.write(b'\n')

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        record(self)
        if self.path.startswith('/v1/models'):
            body = json.dumps({'object':'list','data':[{'id':'mock-model','object':'model','created':0,'owned_by':'mock'}]}).encode()
        else:
            body = b'{}'
        self.send_response(200)
        self.send_header('content-type','application/json')
        self.send_header('content-length',str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        data = self.rfile.read(int(self.headers.get('content-length','0')))
        record(self, data)
        try:
            payload = json.loads(data or b'{}')
        except Exception:
            payload = {}
        if payload.get('stream'):
            chunks = [
                {'id':'chatcmpl-mock','object':'chat.completion.chunk','created':0,'model':'mock-model','choices':[{'index':0,'delta':{'role':'assistant','content':'DONE'},'finish_reason':None}]},
                {'id':'chatcmpl-mock','object':'chat.completion.chunk','created':0,'model':'mock-model','choices':[{'index':0,'delta':{},'finish_reason':'stop'}], 'usage':{'prompt_tokens':1,'completion_tokens':1,'total_tokens':2}},
            ]
            body = ''.join('data: ' + json.dumps(chunk) + '\n\n' for chunk in chunks).encode() + b'data: [DONE]\n\n'
            self.send_response(200)
            self.send_header('content-type','text/event-stream')
            self.send_header('cache-control','no-cache')
            self.send_header('content-length',str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            body = json.dumps({'id':'chatcmpl-mock','object':'chat.completion','created':0,'model':'mock-model','choices':[{'index':0,'message':{'role':'assistant','content':'DONE'},'finish_reason':'stop'}],'usage':{'prompt_tokens':1,'completion_tokens':1,'total_tokens':2}}).encode()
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

python3 -u "$tmp/mock_openai.py" "$tmp/openai-captured.txt" >"$tmp/mock.out" 2>"$tmp/mock.err" &
mock_pid=$!
trap 'kill "$mock_pid" 2>/dev/null || true; "$CC_OFFLINE_PROGRAM_ROOT/current/scripts/stop.sh" >/dev/null 2>&1 || true' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$tmp/mock.out" ] && break; sleep 0.2; done
port=$(head -n1 "$tmp/mock.out")
printf '%s' "$port" | grep -Eq '^[0-9]+$'

(unset CLAUDE_CONFIG_DIR; "$stage/scripts/install.sh" --user >/dev/null)
printf 'mock-upstream-key\n' >"$tmp/upstream.key"
chmod 600 "$tmp/upstream.key"
export NO_PROXY=127.0.0.1,localhost
export no_proxy=127.0.0.1,localhost
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/configure.sh" --non-interactive \
  --api-base "http://127.0.0.1:$port/v1" \
  --model mock-model \
  --api-key-file "$tmp/upstream.key" \
  --adapter-port 4399 >/dev/null
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/start.sh" >/dev/null

set +e
(
  cd "$tmp/work" &&
  HOME="$tmp/home" NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost \
    timeout 30 "$CC_OFFLINE_BIN_DIR/cc" -p 'hello' --output-format json
) >"$tmp/cc.out" 2>"$tmp/cc.err"
cc_code=$?
set -e
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/stop.sh" >/dev/null
[ "$cc_code" -eq 0 ]
grep -q 'DONE' "$tmp/cc.out"
[ -s "$tmp/openai-captured.txt" ]
grep -q 'UNIQUE-CC-MOCK-GLOBAL-MARKER-64d2aa' "$tmp/openai-captured.txt"
grep -q 'cc-kit-rg' "$tmp/openai-captured.txt"
grep -q 'cc-kit-zg' "$tmp/openai-captured.txt"
grep -q 'zg discovers, rg verifies, source code proves' "$tmp/openai-captured.txt"
grep -q -- '- ce-plan' "$tmp/openai-captured.txt"
grep -q -- '- html-prototype' "$tmp/openai-captured.txt"
printf 'full cc launcher -> adapter -> mock upstream session passed\n'

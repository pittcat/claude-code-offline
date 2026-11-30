#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo_root=$(pwd)
stage="build/stage/cc-offline-kit-linux-x86_64"
[ -x "$stage/bin/claude" ] || { echo "missing staged Claude binary; run make build" >&2; exit 2; }
[ -x "$stage/scripts/sync-bundled-tools.sh" ] || { echo "missing bundled-tool sync script in stage" >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-claude-loading.XXXXXX)
printf 'claude-loading-test-workdir=%s\n' "$tmp"
mkdir -p "$tmp/config" "$tmp/home" "$tmp/work"
cat >"$tmp/config/CLAUDE.md" <<'EOF'
# 个人指令

UNIQUE-KIT-GLOBAL-MARKER-9d31bc
EOF
CC_OFFLINE_CONFIG_HOME="$tmp/config" "$stage/scripts/sync-bundled-tools.sh" install >/dev/null

cat >"$tmp/mock_anthropic.py" <<'PY'
import json
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

capture = sys.argv[1]

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        data = self.rfile.read(int(self.headers.get('content-length', '0')))
        with open(capture, 'ab') as fh:
            fh.write(('---%s %s---\n' % (self.command, self.path)).encode())
            fh.write(data)
            fh.write(b'\n')
        try:
            payload = json.loads(data or b'{}')
        except Exception:
            payload = {}
        if payload.get('stream'):
            events = [
                {'type':'message_start','message':{'id':'msg_test','type':'message','role':'assistant','model':'claude-code','content':[],'stop_reason':None,'stop_sequence':None,'usage':{'input_tokens':1,'output_tokens':0}}},
                {'type':'content_block_start','index':0,'content_block':{'type':'text','text':''}},
                {'type':'content_block_delta','index':0,'delta':{'type':'text_delta','text':'DONE'}},
                {'type':'content_block_stop','index':0},
                {'type':'message_delta','delta':{'stop_reason':'end_turn','stop_sequence':None},'usage':{'output_tokens':1}},
                {'type':'message_stop'},
            ]
            body = ''.join('event: ' + event['type'] + '\ndata: ' + json.dumps(event) + '\n\n' for event in events).encode()
            self.send_response(200)
            self.send_header('content-type', 'text/event-stream')
            self.send_header('cache-control', 'no-cache')
            self.send_header('content-length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
        else:
            body = json.dumps({'id':'msg_test','type':'message','role':'assistant','model':'claude-code','content':[{'type':'text','text':'DONE'}],'stop_reason':'end_turn','stop_sequence':None,'usage':{'input_tokens':1,'output_tokens':1}}).encode()
            self.send_response(200)
            self.send_header('content-type', 'application/json')
            self.send_header('content-length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)

server = HTTPServer(('127.0.0.1', 0), Handler)
print(server.server_port, flush=True)
threading.Thread(target=server.serve_forever, daemon=True).start()
while True:
    time.sleep(1)
PY

python3 -u "$tmp/mock_anthropic.py" "$tmp/captured.txt" >"$tmp/server.out" 2>"$tmp/server.err" &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do
  [ -s "$tmp/server.out" ] && break
  sleep 0.2
done
port=$(head -n1 "$tmp/server.out")
printf '%s' "$port" | grep -Eq '^[0-9]+$'

set +e
(
  cd "$tmp/work" &&
  timeout 20 env -u ANTHROPIC_API_KEY \
    HOME="$tmp/home" \
    CLAUDE_CONFIG_DIR="$tmp/config" \
    ANTHROPIC_BASE_URL="http://127.0.0.1:$port" \
    ANTHROPIC_AUTH_TOKEN=test-token \
    ANTHROPIC_MODEL=claude-code \
    DISABLE_TELEMETRY=1 DISABLE_ERROR_REPORTING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
    NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost \
    "$repo_root/$stage/bin/claude" -p 'hello' --output-format json
) >"$tmp/claude.out" 2>"$tmp/claude.err"
claude_code=$?
set -e
[ "$claude_code" -eq 0 ]
[ -s "$tmp/captured.txt" ]
grep -q 'UNIQUE-KIT-GLOBAL-MARKER-9d31bc' "$tmp/captured.txt"
grep -q 'cc-kit-rg' "$tmp/captured.txt"
grep -q 'cc-kit-zg' "$tmp/captured.txt"
grep -q 'zg discovers, rg verifies, source code proves' "$tmp/captured.txt"
grep -q -- '- ce-plan' "$tmp/captured.txt"
grep -q -- '- html-prototype' "$tmp/captured.txt"
printf 'claude global instructions and bundled skills appeared in first API request\n'

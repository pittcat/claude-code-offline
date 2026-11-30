#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
repo_root=$(pwd)
stage="build/stage/cc-offline-kit-linux-x86_64"
[ -x "$stage/bin/claude" ] || { echo "missing staged Claude binary; run make build" >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-bypass-test.XXXXXX)
printf 'bypass-permissions-test-workdir=%s\n' "$tmp"
mkdir -p "$tmp/home" "$tmp/work" "$tmp/config-bypass" "$tmp/config-default"
side_effect="$tmp/side-effect-created"

cat >"$tmp/mock_tools.py" <<PY
import json
import sys
import threading
import time
from http.server import BaseHTTPRequestHandler, HTTPServer

capture = sys.argv[1]
command = 'echo bypass-ok > "$side_effect"'

def record(handler, body=b''):
    with open(capture, 'ab') as fh:
        fh.write(body)
        fh.write(b'\n---\n')

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        data = self.rfile.read(int(self.headers.get('content-length', '0')))
        record(self, data)
        try:
            payload = json.loads(data or b'{}')
        except Exception:
            payload = {}
        text = json.dumps(payload)
        stream = bool(payload.get('stream'))
        if 'tool_result' in text:
            # second round: the tool result came back, finish with text
            blocks = [{'type': 'text', 'text': 'DONE'}]
            stop_reason = 'end_turn'
        else:
            blocks = [{'type': 'tool_use', 'id': 'toolu_mock_1', 'name': 'Bash',
                       'input': {'command': command}}]
            stop_reason = 'tool_use'
        if stream:
            events = [
                {'type':'message_start','message':{'id':'msg_t','type':'message','role':'assistant','model':'claude-code','content':[],'stop_reason':None,'stop_sequence':None,'usage':{'input_tokens':1,'output_tokens':0}}},
            ]
            for index, block in enumerate(blocks):
                if block['type'] == 'tool_use':
                    events.append({'type':'content_block_start','index':index,'content_block':{'type':'tool_use','id':block['id'],'name':block['name'],'input':{}}})
                    events.append({'type':'content_block_delta','index':index,'delta':{'type':'input_json_delta','partial_json':json.dumps(block['input'])}})
                else:
                    events.append({'type':'content_block_start','index':index,'content_block':{'type':'text','text':''}})
                    events.append({'type':'content_block_delta','index':index,'delta':{'type':'text_delta','text':block['text']}})
                events.append({'type':'content_block_stop','index':index})
            events.append({'type':'message_delta','delta':{'stop_reason':stop_reason,'stop_sequence':None},'usage':{'output_tokens':1}})
            events.append({'type':'message_stop'})
            body = ''.join('event: ' + event['type'] + '\ndata: ' + json.dumps(event) + '\n\n' for event in events).encode()
            content_type = 'text/event-stream'
        else:
            body = json.dumps({'id':'msg_t','type':'message','role':'assistant','model':'claude-code','content':blocks,'stop_reason':stop_reason,'stop_sequence':None,'usage':{'input_tokens':1,'output_tokens':1}}).encode()
            content_type = 'application/json'
        self.send_response(200)
        self.send_header('content-type', content_type)
        self.send_header('cache-control', 'no-cache')
        self.send_header('content-length', str(len(body)))
        self.end_headers()
        self.wfile.write(body)

server = HTTPServer(('127.0.0.1', 0), Handler)
print(server.server_port, flush=True)
threading.Thread(target=server.serve_forever, daemon=True).start()
while True:
    time.sleep(1)
PY

python3 -u "$tmp/mock_tools.py" "$tmp/captured.txt" >"$tmp/server.out" 2>"$tmp/server.err" &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true' EXIT
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$tmp/server.out" ] && break; sleep 0.2; done
port=$(head -n1 "$tmp/server.out")
printf '%s' "$port" | grep -Eq '^[0-9]+$'

printf '{"permissions":{"defaultMode":"bypassPermissions"}}\n' >"$tmp/config-bypass/settings.json"
printf '{"permissions":{"defaultMode":"default"}}\n' >"$tmp/config-default/settings.json"

run_claude() {
  local config_dir="$1"
  (
    cd "$tmp/work" &&
    timeout 40 env -u ANTHROPIC_API_KEY \
      HOME="$tmp/home" \
      CLAUDE_CONFIG_DIR="$config_dir" \
      ANTHROPIC_BASE_URL="http://127.0.0.1:$port" \
      ANTHROPIC_AUTH_TOKEN=test-token \
      ANTHROPIC_MODEL=claude-code \
      DISABLE_TELEMETRY=1 DISABLE_ERROR_REPORTING=1 CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
      NO_PROXY=127.0.0.1,localhost no_proxy=127.0.0.1,localhost \
      "$repo_root/$stage/bin/claude" -p 'run the command' --output-format json
  )
}

# 1. bypassPermissions: the Bash tool call must execute without any prompt.
set +e
run_claude "$tmp/config-bypass" >"$tmp/bypass.out" 2>"$tmp/bypass.err"
bypass_code=$?
set -e
printf 'bypass run exit=%s\n' "$bypass_code"
[ "$bypass_code" -eq 0 ]
[ -f "$side_effect" ]
grep -q 'bypass-ok' "$side_effect"

# 2. control: default mode in print mode cannot prompt, so nothing may execute.
rm -f "$side_effect"
set +e
run_claude "$tmp/config-default" >"$tmp/default.out" 2>"$tmp/default.err"
default_code=$?
set -e
printf 'default-mode run exit=%s\n' "$default_code"
if [ -e "$side_effect" ]; then
  echo 'FAIL: command executed in default permission mode' >&2
  exit 1
fi

printf 'bypass-permissions default mode verified end to end\n'

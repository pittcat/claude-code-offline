#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY

# Verifies UPSTREAM_TIMEOUT_SECONDS against a deliberately slow OpenAI-compatible
# upstream. Requires CC_OFFLINE_PROGRAM_ROOT/CONFIG_HOME/STATE_HOME for an
# already-installed kit, or uses the default user installation paths.
program_root="${CC_OFFLINE_PROGRAM_ROOT:-$HOME/.local/opt/cc-offline-kit}"
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"
state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"
[ -x "$program_root/current/scripts/configure.sh" ] || { echo 'missing installed kit' >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-timeout-test.XXXXXX)
adapter_port="${ADAPTER_PORT_TEST:-4322}"
upstream_port="${UPSTREAM_PORT_TEST:-4399}"
cleanup() {
  "$program_root/current/scripts/stop.sh" >/dev/null 2>&1 || true
  [ ! -f "$tmp/slow.pid" ] || kill "$(cat "$tmp/slow.pid")" >/dev/null 2>&1 || true
}
trap cleanup EXIT

python3 - "$upstream_port" >"$tmp/slow-server.out" 2>"$tmp/slow-server.err" <<'PY' &
import json, sys, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
port=int(sys.argv[1])
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        n=int(self.headers.get('content-length','0') or 0)
        self.rfile.read(n)
        time.sleep(8)
        body=json.dumps({'id':'slow','object':'chat.completion','created':0,'model':'slow-model','choices':[{'index':0,'message':{'role':'assistant','content':'late'},'finish_reason':'stop'}]}).encode()
        self.send_response(200); self.send_header('Content-Type','application/json'); self.send_header('Content-Length',str(len(body))); self.end_headers(); self.wfile.write(body)
    def log_message(self, *args): pass
ThreadingHTTPServer(('127.0.0.1',port),H).serve_forever()
PY
slow_pid=$!
printf '%s\n' "$slow_pid" >"$tmp/slow.pid"
sleep 1
printf 'timeout-test-key\n' >"$tmp/upstream.key"; chmod 600 "$tmp/upstream.key"
"$program_root/current/scripts/stop.sh" >/dev/null 2>&1 || true
"$program_root/current/scripts/configure.sh" --non-interactive \
  --api-base "http://127.0.0.1:$upstream_port/v1" \
  --model timeout-model \
  --api-key-file "$tmp/upstream.key" \
  --adapter-port "$adapter_port" \
  --timeout 2 >/dev/null
"$program_root/current/scripts/start.sh" >/dev/null
set -a; . "$config_home/config.env"; set +a

payload='{"model":"claude-code","max_tokens":16,"messages":[{"role":"user","content":"say OK"}]}'
started=$(date +%s)
set +e
response=$(curl -sS --noproxy '*' --max-time 20 \
  -H "Authorization: Bearer $LOCAL_ADAPTER_KEY" \
  -H 'Content-Type: application/json' \
  -H 'anthropic-version: 2023-06-01' \
  -d "$payload" \
  -w '\nHTTP_STATUS=%{http_code}\n' \
  "http://$ADAPTER_HOST:$ADAPTER_PORT/v1/messages" 2>&1)
curl_code=$?
set -e
elapsed=$(( $(date +%s) - started ))
printf '%s\n' "$response" >"$tmp/response.txt"
printf 'timeout elapsed=%ss curl_exit=%s\n' "$elapsed" "$curl_code"
cat "$tmp/response.txt" | scripts/redact-secrets.sh

[ "$curl_code" -eq 0 ]
[ "$elapsed" -lt 20 ]
status=$(printf '%s\n' "$response" | sed -n 's/^HTTP_STATUS=//p' | tail -n1)
case "$status" in 400|408|500|502|503|504) ;; *) echo "unexpected timeout HTTP status: $status" >&2; exit 1 ;; esac
printf '%s\n' "$response" | tr 'A-Z' 'a-z' | grep -Eq 'timeout|timed out|deadline' || { echo 'timeout response lacks a clear timeout error' >&2; exit 1; }
printf 'timeout mapping test passed status=%s elapsed=%ss\n' "$status" "$elapsed"

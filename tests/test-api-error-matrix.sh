#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
unset http_proxy https_proxy HTTP_PROXY HTTPS_PROXY

# Verifies Anthropic Messages error mapping against a controllable fake
# OpenAI-compatible upstream. Requires an installed kit via
# CC_OFFLINE_PROGRAM_ROOT/CC_OFFLINE_CONFIG_HOME/CC_OFFLINE_STATE_HOME.
program_root="${CC_OFFLINE_PROGRAM_ROOT:-$HOME/.local/opt/cc-offline-kit}"
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"
state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"
[ -x "$program_root/current/scripts/configure.sh" ] || { echo 'missing installed kit' >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-api-errors.XXXXXX)
upstream_port="${UPSTREAM_PORT_TEST:-4398}"
adapter_port="${ADAPTER_PORT_TEST:-4330}"
mode_file="$tmp/upstream-mode"
printf 'ok\n' >"$mode_file"
cleanup() {
  "$program_root/current/scripts/stop.sh" >/dev/null 2>&1 || true
  [ ! -f "$tmp/upstream.pid" ] || kill "$(cat "$tmp/upstream.pid")" >/dev/null 2>&1 || true
}
trap cleanup EXIT

python3 - "$mode_file" "$upstream_port" >"$tmp/upstream.out" 2>"$tmp/upstream.err" <<'PY' &
import json, sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
mode_path, port = sys.argv[1], int(sys.argv[2])

def mode():
    try:
        return open(mode_path, encoding='utf-8').read().strip() or 'ok'
    except OSError:
        return 'ok'

def payload_for(m):
    if m == 'rate_limit':
        return 429, {'error': {'message': 'rate limit exceeded', 'type': 'rate_limit_error'}}
    if m == 'server_error':
        return 500, {'error': {'message': 'internal upstream error', 'type': 'server_error'}}
    if m == 'context':
        return 400, {'error': {'message': 'maximum context length exceeded', 'type': 'context_length_exceeded'}}
    if m == 'bad_request':
        return 400, {'error': {'message': 'bad request', 'type': 'invalid_request_error'}}
    return 200, {
        'id': 'chatcmpl-matrix', 'object': 'chat.completion', 'created': 0,
        'model': 'matrix-model',
        'choices': [{'index': 0, 'message': {'role': 'assistant', 'content': 'OK'}, 'finish_reason': 'stop'}],
        'usage': {'prompt_tokens': 1, 'completion_tokens': 1, 'total_tokens': 2},
    }

class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        length = int(self.headers.get('content-length', '0') or 0)
        self.rfile.read(length)
        status, body = payload_for(mode())
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)
    def log_message(self, *args):
        pass

ThreadingHTTPServer(('127.0.0.1', port), Handler).serve_forever()
PY
upstream_pid=$!
printf '%s\n' "$upstream_pid" >"$tmp/upstream.pid"
sleep 1

printf 'matrix-upstream-key\n' >"$tmp/upstream.key"
chmod 600 "$tmp/upstream.key"
"$program_root/current/scripts/stop.sh" >/dev/null 2>&1 || true
"$program_root/current/scripts/configure.sh" --non-interactive \
  --api-base "http://127.0.0.1:$upstream_port/v1" \
  --model matrix-model \
  --api-key-file "$tmp/upstream.key" \
  --adapter-port "$adapter_port" \
  --timeout 10 >/dev/null
"$program_root/current/scripts/start.sh" >/dev/null
set -a; . "$config_home/config.env"; set +a

post_messages() {
  local body_file="$1"
  curl -sS --noproxy '*' --max-time 30 \
    -H "Authorization: Bearer $LOCAL_ADAPTER_KEY" \
    -H 'Content-Type: application/json' \
    -H 'anthropic-version: 2023-06-01' \
    -d '{"model":"claude-code","max_tokens":16,"messages":[{"role":"user","content":"say OK"}]}' \
    -o "$body_file" -w '%{http_code}' \
    "http://$ADAPTER_HOST:$ADAPTER_PORT/v1/messages"
}

expect_status() {
  local name="$1"
  local mode="$2"
  shift 2
  local body_file="$tmp/$name.json"
  printf '%s\n' "$mode" >"$mode_file"
  sleep 1
  local status allowed=0 expected
  status=$(post_messages "$body_file")
  printf '%s status=%s mode=%s\n' "$name" "$status" "$mode"
  scripts/redact-secrets.sh <"$body_file" >"$tmp/$name.redacted"
  for expected in "$@"; do
    [ "$status" = "$expected" ] && allowed=1 && break
  done
  if [ "$allowed" -ne 1 ]; then
    echo "$name: unexpected status $status (expected $*)" >&2
    cat "$tmp/$name.redacted" >&2
    exit 1
  fi
  if grep -q 'matrix-upstream-key\|sk-local-' "$body_file"; then
    echo "$name: error response echoes credential material" >&2
    exit 1
  fi
}

expect_status ok ok 200
expect_status rate-limit rate_limit 429 500 502 503 504
expect_status server-error server_error 500 502 503 504
expect_status context-overflow context 400 413
expect_status bad-request bad_request 400 422

context_body=$(tr 'A-Z' 'a-z' <"$tmp/context-overflow.json")
printf '%s' "$context_body" | grep -Eq 'context|token|length' || { echo 'context error lacks a clear context/token message' >&2; exit 1; }

printf 'api error-matrix tests passed\n'

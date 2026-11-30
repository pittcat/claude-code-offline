#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

: "${UPSTREAM_API_BASE:?set UPSTREAM_API_BASE}"
: "${UPSTREAM_API_KEY:?set UPSTREAM_API_KEY}"
: "${UPSTREAM_MODEL:?set UPSTREAM_MODEL}"

python3 - <<'PY'
import json, os, sys, urllib.request, urllib.error
base=os.environ['UPSTREAM_API_BASE'].rstrip('/')
key=os.environ['UPSTREAM_API_KEY']
model=os.environ['UPSTREAM_MODEL']

def post(api_key, model_name):
    payload={'model':model_name,'messages':[{'role':'user','content':'ping'}],'max_tokens':8}
    req=urllib.request.Request(base+'/chat/completions',data=json.dumps(payload).encode(),method='POST',headers={'Content-Type':'application/json','Authorization':'Bearer '+api_key})
    try:
        with urllib.request.urlopen(req,timeout=30) as resp:
            return resp.status, resp.read()[:160].decode('utf-8','replace')
    except urllib.error.HTTPError as exc:
        return exc.code, exc.read()[:240].decode('utf-8','replace')
    except Exception as exc:
        return None, type(exc).__name__+': '+str(exc)

bad_key_status, bad_key_body = post('invalid-offline-kit-probe', model)
bad_model_status, bad_model_body = post(key, 'definitely-not-a-real-model-offline-kit')
print(json.dumps({
  'invalid_key_status': bad_key_status,
  'invalid_key_error_prefix': bad_key_body[:120],
  'invalid_model_status': bad_model_status,
  'invalid_model_error_prefix': bad_model_body[:120],
}, indent=2))
if bad_key_status not in (401, 403):
    print('invalid key did not map to 401/403', file=sys.stderr)
    sys.exit(1)
if bad_model_status not in (400, 403, 404):
    print('invalid model did not map to a clear client error', file=sys.stderr)
    sys.exit(1)
if 'invalid-offline-kit-probe' in bad_key_body or key in bad_model_body:
    print('error response echoes credential material', file=sys.stderr)
    sys.exit(1)
PY
printf 'api error-mapping tests passed\n'

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Redaction helper must remove realistic bearer/upstream/local key material.
secret="sk-$(printf 'test%s' 1234567890abcdef)"
redacted=$(printf 'Authorization: Bearer %s\nUPSTREAM_API_KEY=%s\n' "$secret" "$secret" | scripts/redact-secrets.sh)
if printf '%s' "$redacted" | grep -q "$secret"; then
  echo 'redact-secrets.sh left a secret unredacted' >&2
  exit 1
fi

# Adapter YAML must reference secrets through the environment, not inline values.
grep -q 'os.environ/UPSTREAM_API_KEY' adapter/config.yaml.template
grep -q 'os.environ/LOCAL_ADAPTER_KEY' adapter/config.yaml.template
if grep -qF "$secret" adapter/config.yaml.template; then exit 1; fi

# Safe network defaults.
grep -q 'ADAPTER_HOST=127.0.0.1' config/env.example
grep -q 'adapter_host="${ADAPTER_HOST:-127.0.0.1}"' adapter/launch.sh
grep -q '0.0.0.0 requires --allow-remote-adapter' installer/configure.sh

printf 'security static tests passed\n'

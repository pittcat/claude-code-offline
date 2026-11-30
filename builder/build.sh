#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

force="${FORCE:-0}"
mkdir -p build
builder/check-build-host.sh --json build/build-host-report.json
builder/fetch-claude.sh
builder/fetch-python-runtime.sh
builder/prepare-wheelhouse.sh
builder/fetch-bundled-tools.sh
builder/verify-artifacts.sh
if [ "$force" = 1 ]; then
    builder/package.sh --force
else
    builder/package.sh
fi

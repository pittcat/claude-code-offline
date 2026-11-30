#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/lib-common.sh
. builder/pins.env

out_dir="${1:-build/wheelhouse}"
python_bin="${2:-build/python-runtime/python/bin/python3}"
requirements="adapter/requirements-lock.txt"
[ -x "$python_bin" ] || cc_die "Python runtime missing: $python_bin"
[ -f "$requirements" ] || cc_die "missing $requirements"

mkdir -p "$out_dir"
find "$out_dir" -mindepth 1 -maxdepth 1 -type f -delete

if ! "$python_bin" -m pip --version >/dev/null 2>&1; then
    "$python_bin" -m ensurepip --upgrade
fi
"$python_bin" -m pip download --no-cache-dir --only-binary=:all: \
    --dest "$out_dir" -r "$requirements"

count=$(find "$out_dir" -maxdepth 1 -type f -name '*.whl' | wc -l)
[ "$count" -gt 0 ] || cc_die 'no wheels downloaded'
if find "$out_dir" -maxdepth 1 -type f ! -name '*.whl' | grep -q .; then
    find "$out_dir" -maxdepth 1 -type f ! -name '*.whl' -print >&2
    cc_die 'non-wheel artifact downloaded'
fi
python3 - "$out_dir" "$requirements" "$LITELLM_VERSION" <<'PY'
import hashlib, json, sys, time
from pathlib import Path
out, requirements, litellm_version = sys.argv[1:]
files = []
for path in sorted(Path(out).glob('*.whl')):
    files.append({
        'file': path.name,
        'size': path.stat().st_size,
        'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
    })
record = {
    'component': 'python-wheelhouse',
    'litellm_version': litellm_version,
    'requirements_lock': requirements,
    'wheel_count': len(files),
    'files': files,
    'generated_at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
}
Path(out, 'wheelhouse-manifest.json').write_text(json.dumps(record, indent=2) + '\n')
PY
printf 'wheelhouse=%s wheels=%s\n' "$out_dir" "$count"

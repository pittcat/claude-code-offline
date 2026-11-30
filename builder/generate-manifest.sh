#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/lib-common.sh

stage="${1:-}"
[ -n "$stage" ] || cc_die 'usage: builder/generate-manifest.sh <staging-dir>'
[ -d "$stage" ] || cc_die "staging directory missing: $stage"

if grep -R -I -n -E 'sk-[A-Za-z0-9._-]{12,}' "$stage/config" "$stage/adapter" "$stage/scripts" "$stage/bin/cc" "$stage/README.txt" 2>/dev/null; then
    cc_die 'possible literal secret in package text files'
fi

if [ -f "$stage/VERSION" ]; then manifest_version=$(cat "$stage/VERSION"); else manifest_version=$(cat VERSION); fi
python3 - "$stage" "$manifest_version" <<'PY'
import hashlib, json, os, socket, sys, time
from pathlib import Path
stage = Path(sys.argv[1])
version = sys.argv[2]
files = []
for path in sorted(p for p in stage.rglob('*') if p.is_file()):
    rel = path.relative_to(stage).as_posix()
    if rel in {'manifest.json', 'SHA256SUMS'}:
        continue
    files.append({
        'path': rel,
        'size': path.stat().st_size,
        'sha256': hashlib.sha256(path.read_bytes()).hexdigest(),
        'mode': oct(path.stat().st_mode & 0o777),
    })
manifest = {
    'package': 'cc-offline-kit',
    'package_version': version,
    'platform': 'linux-x86_64',
    'generated_at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
    'build_host': socket.gethostname(),
    'file_count': len(files),
    'files': files,
}
(stage / 'manifest.json').write_text(json.dumps(manifest, indent=2) + '\n')
with (stage / 'SHA256SUMS').open('w') as fh:
    for item in files:
        fh.write(f"{item['sha256']}  {item['path']}\n")
print(f"manifest files={len(files)} stage={stage}")
PY

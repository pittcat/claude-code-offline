#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/lib-common.sh
. builder/pins.env

version="$CLAUDE_CODE_VERSION"
out_dir=""
force=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --version) version="$2"; shift 2 ;;
        --output-dir) out_dir="$2"; shift 2 ;;
        --force) force=1; shift ;;
        *) cc_die "unknown argument: $1" ;;
    esac
done
out_dir="${out_dir:-build/claude/$version}"
mkdir -p "$out_dir"
binary="$out_dir/claude"
manifest="$out_dir/manifest.json"
metadata="$out_dir/metadata.json"
base="$CLAUDE_DOWNLOAD_BASE_URL"
platform=linux-x64

cc_download "$base/$version/manifest.json" "$manifest"
read -r expected_sha expected_size <<EOF2
$(python3 - "$manifest" "$platform" <<'PY'
import json, sys
m = json.load(open(sys.argv[1]))
p = m.get("platforms", {}).get(sys.argv[2])
if not p:
    raise SystemExit("platform missing from manifest")
print(p["checksum"], p["size"])
PY
)
EOF2
[ -n "$expected_sha" ] || cc_die "empty checksum in Claude manifest"

if [ -f "$binary" ] && [ "$force" -eq 0 ] && [ "$(cc_sha256 "$binary")" = "$expected_sha" ]; then
    cc_info "claude $version already present and checksum-verified"
else
    tmp="$out_dir/claude.download"
    cc_download "$base/$version/$platform/claude" "$tmp"
    actual_sha=$(cc_sha256 "$tmp")
    actual_size=$(stat -c '%s' "$tmp")
    [ "$actual_sha" = "$expected_sha" ] || { rm -f "$tmp"; cc_die "Claude checksum mismatch" ; }
    [ "$actual_size" = "$expected_size" ] || { rm -f "$tmp"; cc_die "Claude size mismatch" ; }
    mv "$tmp" "$binary"
    chmod 755 "$binary"
fi

file_out=$(file -L "$binary")
printf '%s' "$file_out" | grep -q 'ELF 64-bit' || cc_die "Claude artifact is not an ELF64 binary"
printf '%s' "$file_out" | grep -q 'x86-64' || cc_die "Claude artifact is not x86-64"
version_out=$("$binary" --version 2>&1 | head -n1)
ldd_out=$(ldd "$binary" 2>&1 || true)
python3 - "$metadata" "$version" "$expected_sha" "$expected_size" "$version_out" "$file_out" "$ldd_out" "$base/$version/$platform/claude" <<'PY'
import json, sys, time
path, version, sha, size, version_out, file_out, ldd_out, url = sys.argv[1:]
record = {
    "component": "claude-code",
    "version": version,
    "source_url": url,
    "sha256": sha,
    "size": int(size),
    "version_output": version_out,
    "file_output": file_out,
    "ldd_output": ldd_out,
    "fetched_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
}
with open(path, "w", encoding="utf-8") as fh:
    json.dump(record, fh, indent=2)
    fh.write("\n")
PY
printf 'claude=%s version_output=%s\n' "$binary" "$version_out"

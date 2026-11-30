#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/lib-common.sh
. builder/pins.env

out_dir="${1:-build/python-runtime}"
mkdir -p "$out_dir"
archive="$out_dir/$PYTHON_BUILD_STANDALONE_ASSET"
python_root="$out_dir/python"
metadata="$out_dir/metadata.json"

if [ ! -f "$archive" ] || [ "$(cc_sha256 "$archive")" != "$PYTHON_BUILD_STANDALONE_SHA256" ]; then
    tmp="$archive.download"
    cc_download "$PYTHON_BUILD_STANDALONE_URL" "$tmp"
    [ "$(cc_sha256 "$tmp")" = "$PYTHON_BUILD_STANDALONE_SHA256" ] || { rm -f "$tmp"; cc_die 'Python runtime checksum mismatch'; }
    mv "$tmp" "$archive"
else
    cc_info 'Python runtime archive already present and checksum-verified'
fi

if [ ! -x "$python_root/bin/python3" ]; then
    tmpdir=$(mktemp -d "$out_dir/extract.XXXXXX")
    tar -xzf "$archive" -C "$tmpdir"
    [ -x "$tmpdir/python/bin/python3" ] || cc_die 'Python archive lacks python/bin/python3'
    rm -rf "$python_root"
    mv "$tmpdir/python" "$python_root"
    rm -rf "$tmpdir"
fi

version_out=$("$python_root/bin/python3" --version 2>&1)
printf '%s' "$version_out" | grep -q "$PYTHON_VERSION" || cc_die "unexpected Python version: $version_out"
python3 - "$metadata" "$PYTHON_VERSION" "$PYTHON_BUILD_STANDALONE_RELEASE" "$PYTHON_BUILD_STANDALONE_URL" "$PYTHON_BUILD_STANDALONE_SHA256" "$version_out" <<'PY'
import json, sys, time
path, version, release, url, sha, version_out = sys.argv[1:]
record = {
    "component": "python-runtime",
    "python_version": version,
    "python_build_standalone_release": release,
    "source_url": url,
    "sha256": sha,
    "version_output": version_out,
    "fetched_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
}
with open(path, "w", encoding="utf-8") as fh:
    json.dump(record, fh, indent=2)
    fh.write("\n")
PY
printf 'python_runtime=%s version=%s\n' "$python_root" "$version_out"

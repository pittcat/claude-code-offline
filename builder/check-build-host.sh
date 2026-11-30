#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/lib-common.sh

json_out=""
min_disk_mb=4096
while [ "$#" -gt 0 ]; do
    case "$1" in
        --json) json_out="$2"; shift 2 ;;
        --min-disk-mb) min_disk_mb="$2"; shift 2 ;;
        *) cc_die "unknown argument: $1" ;;
    esac
done

failures=$(mktemp)
trap 'rm -f "$failures"' EXIT
os_id=$( . /etc/os-release 2>/dev/null && printf '%s' "${ID:-unknown}" || printf unknown)
os_version=$( . /etc/os-release 2>/dev/null && printf '%s' "${VERSION_ID:-0}" || printf 0)
arch=$(uname -m)
glibc=$(ldd --version 2>/dev/null | sed -n '1s/.* \([0-9][0-9.]*\)$/\1/p' | head -n1)
free_mb=$(df -Pm . | awk 'NR==2 {print $4}')

[ "$os_id" = ubuntu ] || echo "host OS is $os_id, expected ubuntu" >>"$failures"
cc_version_at_least "$os_version" "20.04" || echo "Ubuntu $os_version is below 20.04" >>"$failures"
[ "$arch" = x86_64 ] || echo "architecture is $arch, expected x86_64" >>"$failures"
cc_version_at_least "${glibc:-0}" "2.31" || echo "glibc ${glibc:-unknown} is below 2.31" >>"$failures"
[ "${free_mb:-0}" -ge "$min_disk_mb" ] || echo "free disk ${free_mb:-0}MiB is below ${min_disk_mb}MiB" >>"$failures"

missing=""
for cmd in bash python3 tar sha256sum file find awk sed grep; do
    command -v "$cmd" >/dev/null 2>&1 || missing="$missing $cmd"
done
if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    missing="$missing curl-or-wget"
fi
[ -z "$missing" ] || echo "missing commands:$missing" >>"$failures"

python3 - "$json_out" "$os_id" "$os_version" "$arch" "${glibc:-unknown}" "${free_mb:-0}" "$failures" <<'PY'
import json, sys, time
out, os_id, os_version, arch, glibc, free_mb, failures = sys.argv[1:]
problems = open(failures).read().splitlines()
report = {
    "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
    "ok": not problems,
    "os": {"id": os_id, "version": os_version},
    "architecture": arch,
    "glibc": glibc,
    "free_disk_mb": int(free_mb),
    "problems": problems,
}
text = json.dumps(report, indent=2)
print(text)
if out:
    with open(out, "w", encoding="utf-8") as fh:
        fh.write(text + "\n")
PY
if [ -s "$failures" ]; then
    exit 1
fi

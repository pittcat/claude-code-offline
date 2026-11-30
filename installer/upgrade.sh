#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd); current_root=$(cd -- "$script_dir/.." && pwd); . "$script_dir/lib-common.sh"
archive="${1:-}"; [ -f "$archive" ] || cc_die 'usage: upgrade.sh <new-package.tar.gz>'
[ -f "$archive.sha256" ] || cc_die "missing sidecar checksum: $archive.sha256"
( cd "$(dirname "$archive")" && sha256sum --check --quiet "$(basename "$archive").sha256" ) || cc_die 'archive checksum mismatch'
program_root=$(cd -- "$current_root/.." && pwd); state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"; tmp=$(mktemp -d "$state_home/upgrade.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
tar -xzf "$archive" -C "$tmp"
pkg=$(find "$tmp" -mindepth 1 -maxdepth 1 -type d | head -n1); [ -n "$pkg" ] || cc_die 'archive has no package directory'
"$pkg/scripts/checksum.sh" verify "$pkg" || cc_die 'package content checksum mismatch'
"$pkg/scripts/detect-platform.sh" >/dev/null 2>&1 || cc_die 'new package does not support this platform'
py="$pkg/runtime/python/bin/python3"; new_version=$("$py" -c 'import json,sys; print(json.load(open(sys.argv[1]))["package_version"])' "$pkg/manifest.json")
new_release="$program_root/releases/$new_version"; [ ! -e "$new_release" ] || cc_die "release already exists: $new_version"
old_target=$(readlink -f "$program_root/current" 2>/dev/null || true)
"$script_dir/stop.sh" >/dev/null 2>&1 || true
rollback_upgrade() {
  local reason="$1"
  cc_warn "$reason; rolling back"
  if [ -n "$old_target" ]; then
    ln -sfn "$old_target" "$program_root/current"
    bin_dir="${CC_OFFLINE_BIN_DIR:-$HOME/.local/bin}"
    if [ "$(id -u)" -eq 0 ] && [ -z "${CC_OFFLINE_BIN_DIR:-}" ]; then bin_dir=/usr/local/bin; fi
    cc_sync_kit_cli_links "$program_root" "$bin_dir" 0 || cc_warn 'rollback CLI link refresh failed'
    "$old_target/scripts/sync-bundled-tools.sh" install || cc_warn 'rollback bundled-tool sync failed'
  fi
  failed_backup="$state_home/backups/failed-$new_version-$(date +%Y%m%d%H%M%S)"
  mkdir -p "$(dirname "$failed_backup")"
  mv "$new_release" "$failed_backup" 2>/dev/null || true
  [ -n "$old_target" ] && "$old_target/scripts/start.sh" >/dev/null 2>&1 || true
  cc_die "upgrade failed; rollback attempted; failed release moved to $failed_backup"
}

mv "$pkg" "$new_release"
ln -sfn "$new_release" "$program_root/current"
bin_dir="${CC_OFFLINE_BIN_DIR:-$HOME/.local/bin}"
if [ "$(id -u)" -eq 0 ] && [ -z "${CC_OFFLINE_BIN_DIR:-}" ]; then bin_dir=/usr/local/bin; fi
cc_sync_kit_cli_links "$program_root" "$bin_dir" 0 || rollback_upgrade 'new release CLI link refresh failed'
"$new_release/scripts/sync-bundled-tools.sh" install || rollback_upgrade 'new release bundled-tool sync failed'
if "$new_release/scripts/start.sh" >/dev/null 2>&1; then printf 'upgraded to %s; previous release retained\n' "$new_version"; exit 0; fi
rollback_upgrade 'new release failed healthcheck'

#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
package_root=$(cd -- "$script_dir/.." && pwd)
. "$script_dir/lib-common.sh"
mode=user; force=0; min_disk_mb=1600
while [ "$#" -gt 0 ]; do case "$1" in --user) mode=user; shift;; --admin) mode=admin; shift;; --force) force=1; shift;; --min-disk-mb) min_disk_mb="$2"; shift 2;; *) cc_die "unknown argument: $1";; esac; done
printf '%s' "$min_disk_mb" | grep -Eq '^[0-9]+$' || cc_die 'invalid --min-disk-mb value'

if [ "$mode" = admin ]; then program_root="${CC_OFFLINE_PROGRAM_ROOT:-/opt/cc-offline-kit}"; bin_dir="${CC_OFFLINE_BIN_DIR:-/usr/local/bin}"; [ "$(id -u)" -eq 0 ] || cc_die 'admin install requires root'; else program_root="${CC_OFFLINE_PROGRAM_ROOT:-$HOME/.local/opt/cc-offline-kit}"; bin_dir="${CC_OFFLINE_BIN_DIR:-$HOME/.local/bin}"; fi
config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"; state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"
launcher="$bin_dir/cc"
if [ -e "$launcher" ] && [ ! -L "$launcher" ] && [ "$force" -ne 1 ]; then cc_die "$launcher exists and is not a symlink (use --force)"; fi
[ -x "$script_dir/detect-platform.sh" ] && { "$script_dir/detect-platform.sh" >/dev/null || cc_die 'unsupported platform'; }
[ -x "$script_dir/check-dependencies.sh" ] && { "$script_dir/check-dependencies.sh" >/dev/null || cc_die 'missing required system commands'; }
[ -x "$script_dir/checksum.sh" ] && { "$script_dir/checksum.sh" verify "$package_root" || cc_die 'package checksum verification failed'; }
pkg_python="$package_root/runtime/python/bin/python3"; py=python3; [ -x "$pkg_python" ] && py="$pkg_python"
version=$("$py" -c 'import json,sys; print(json.load(open(sys.argv[1]))["package_version"])' "$package_root/manifest.json")
release_dir="$program_root/releases/$version"
disk_path="$program_root"
while [ ! -e "$disk_path" ]; do
  parent=$(dirname -- "$disk_path")
  [ "$parent" != "$disk_path" ] || break
  disk_path="$parent"
done
free_mb=$(df -Pm "$disk_path" 2>/dev/null | awk 'NR==2 {print $4}' || printf 0)
[ "${free_mb:-0}" -ge "$min_disk_mb" ] || cc_die "insufficient disk space: ${free_mb:-0}MiB free, ${min_disk_mb}MiB required"
"$package_root/scripts/sync-bundled-tools.sh" check
if ! mkdir -p "$program_root/releases" "$config_home" "$state_home/logs" "$state_home/backups" "$bin_dir" 2>/dev/null; then
  cc_die "cannot create installation directories under $program_root or $bin_dir"
fi
[ -w "$program_root/releases" ] || cc_die "installation directory is not writable: $program_root/releases"
if [ -e "$release_dir" ] && [ "$force" -ne 1 ]; then [ -f "$release_dir/manifest.json" ] || cc_die "corrupt existing release directory: $release_dir (use --force)"; cc_info "release $version already installed; refreshing links only"; else
  tmp="$program_root/releases/.install-$version.$$"; rm -rf "$tmp"; mkdir -p "$tmp"
  (cd "$package_root" && tar -cf - .) | (cd "$tmp" && tar -xf -)
  if [ -e "$release_dir" ]; then backup="$state_home/backups/replaced-$version-$(date +%Y%m%d%H%M%S)"; mkdir -p "$(dirname "$backup")"; mv "$release_dir" "$backup"; fi
  mv "$tmp" "$release_dir"
fi
"$release_dir/scripts/sync-bundled-tools.sh" install
ln -sfn "$release_dir" "$program_root/current"
ln -sfn "$program_root/current/bin/cc" "$launcher"
kit_rg="$bin_dir/cc-kit-rg"
if [ -e "$kit_rg" ] && [ ! -L "$kit_rg" ] && [ "$force" -ne 1 ]; then
  cc_die "$kit_rg exists and is not a symlink (use --force)"
fi
ln -sfn "$program_root/current/bin/rg" "$kit_rg"
if [ ! -e "$bin_dir/rg" ] && [ ! -L "$bin_dir/rg" ]; then
  ln -s "$program_root/current/bin/rg" "$bin_dir/rg"
elif [ ! -L "$bin_dir/rg" ]; then
  cc_warn "$bin_dir/rg already exists; leaving it untouched (use cc-kit-rg for the bundled ripgrep)"
fi
chmod 700 "$config_home" 2>/dev/null || true
printf 'installed version=%s program=%s config=%s state=%s launcher=%s rg=%s\n' "$version" "$program_root" "$config_home" "$state_home" "$launcher" "$kit_rg"
case ":$PATH:" in *":$bin_dir:"*) ;; *) cc_warn "$bin_dir is not on PATH";; esac

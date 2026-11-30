#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd); release_root=$(cd -- "$script_dir/.." && pwd); . "$script_dir/lib-common.sh"
purge_config=0 purge_state=0 yes=0
while [ "$#" -gt 0 ]; do case "$1" in --purge-config) purge_config=1; shift;; --purge-state) purge_state=1; shift;; --yes) yes=1; shift;; *) cc_die "unknown argument: $1";; esac; done
program_root=$(cd -- "$release_root/.." && pwd); config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"; state_home="${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"; bin_dir="${CC_OFFLINE_BIN_DIR:-$HOME/.local/bin}"
if [ "$yes" -ne 1 ]; then printf 'Uninstall program files from %s? Type yes: ' "$program_root"; read -r answer; [ "$answer" = yes ] || cc_die 'aborted'; fi
"$script_dir/stop.sh" >/dev/null 2>&1 || true
[ -L "$bin_dir/cc" ] && [ "$(readlink -f "$bin_dir/cc")" = "$(readlink -f "$release_root/bin/cc")" ] && rm -f "$bin_dir/cc"
rm -rf "$program_root"
[ "$purge_config" -eq 1 ] && rm -rf "$config_home"
[ "$purge_state" -eq 1 ] && rm -rf "$state_home"
printf 'uninstalled program files; config=%s state=%s\n' "$([ "$purge_config" -eq 1 ] && echo removed || echo retained)" "$([ "$purge_state" -eq 1 ] && echo removed || echo retained)"

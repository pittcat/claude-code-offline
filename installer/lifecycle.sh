#!/usr/bin/env bash
cc_pid_file() { printf '%s/adapter.pid' "${CC_OFFLINE_STATE_HOME:-$HOME/.local/state/cc-offline-kit}"; }
cc_pid_running() { local pid="$1"; [ -n "$pid" ] && [ -d "/proc/$pid" ]; }
cc_pid_is_adapter() { local pid="$1" cmdline=''; cc_pid_running "$pid" || return 1; [ "$(stat -c '%U' "/proc/$pid" 2>/dev/null || true)" = "$(id -un)" ] || return 1; cmdline=$(tr '\0' ' ' <"/proc/$pid/cmdline" 2>/dev/null || true); printf '%s' "$cmdline" | grep -q 'litellm' && printf '%s' "$cmdline" | grep -q 'adapter.yaml'; }

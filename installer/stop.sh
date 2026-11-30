#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd); . "$script_dir/lib-common.sh"; . "$script_dir/lifecycle.sh"
force=0; [ "${1:-}" = '--force' ] && force=1
pid_file=$(cc_pid_file); [ -f "$pid_file" ] || { printf 'adapter not running (no pid file)\n'; exit 0; }
pid=$(cat "$pid_file" 2>/dev/null || true)
if ! cc_pid_is_adapter "$pid"; then rm -f "$pid_file"; printf 'removed stale pid file\n'; exit 0; fi
kill "$pid"
for _ in $(seq 1 15); do cc_pid_running "$pid" || { rm -f "$pid_file"; printf 'adapter stopped\n'; exit 0; }; sleep 1; done
if [ "$force" -eq 1 ]; then kill -KILL "$pid" 2>/dev/null || true; rm -f "$pid_file"; printf 'adapter killed after timeout\n'; else cc_die 'adapter did not stop within timeout; use --force'; fi

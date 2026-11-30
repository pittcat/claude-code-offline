#!/usr/bin/env bash
# Shared shell helpers. This file is sourced, not executed.

cc_info() {
    printf 'INFO: %s\n' "$*" >&2
}

cc_warn() {
    printf 'WARN: %s\n' "$*" >&2
}

cc_die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

cc_require_command() {
    command -v "$1" >/dev/null 2>&1 || cc_die "required command not found: $1"
}

cc_sha256() {
    sha256sum "$1" | awk '{print $1}'
}

cc_download() {
    local url="$1" output="$2"
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 3 --connect-timeout 15 -o "$output" "$url"
    elif command -v wget >/dev/null 2>&1; then
        wget -O "$output" "$url"
    else
        cc_die 'curl or wget is required'
    fi
}

cc_version_at_least() {
    # Usage: cc_version_at_least ACTUAL MINIMUM
    [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -n1)" = "$2" ]
}

cc_port_in_use() {
    local host="$1" port="$2"
    (exec 3<>"/dev/tcp/$host/$port") 2>/dev/null && {
        exec 3>&- 3<&-
        return 0
    }
    return 1
}

cc_redact_stream() {
    sed -E \
        -e 's/(sk-[A-Za-z0-9._-]{4})[A-Za-z0-9._-]+/\1****/g' \
        -e 's/(Authorization:[[:space:]]*Bearer[[:space:]]+)[^[:space:]]+/\1****/Ig' \
        -e 's/(X-Api-Key:[[:space:]]*)[^[:space:]]+/\1****/Ig' \
        -e 's/(UPSTREAM_API_KEY=)[^[:space:]]+/\1****/g' \
        -e 's/(LOCAL_ADAPTER_KEY=)[^[:space:]]+/\1****/g'
}

cc_json_escape() {
    python3 -c 'import json,sys; print(json.dumps(sys.stdin.read().rstrip("\n")))'
}

# Create or refresh kit-owned CLI links for tools present in the active release.
# Stable cc-kit-* names are managed by the kit. Short names are created only
# when absent, or refreshed when they already point into this kit installation.
# Links into the kit are removed when a rollback target no longer contains that
# tool; user-owned files and external symlinks are left untouched.
cc_sync_kit_cli_links() {
    local program_root="$1" bin_dir="$2" force="$3"
    local tool link target short existing
    for tool in rg zg; do
        link="$bin_dir/cc-kit-$tool"
        target="$program_root/current/bin/$tool"
        if [ -e "$target" ]; then
            if [ -e "$link" ] && [ ! -L "$link" ] && [ "$force" -ne 1 ]; then
                printf 'ERROR: %s exists and is not a symlink (use --force)\n' "$link" >&2
                return 1
            fi
            ln -sfn "$target" "$link"
        elif [ -L "$link" ]; then
            existing=$(readlink "$link")
            case "$existing" in "$program_root"/*) rm -f "$link";; esac
        fi

        short="$bin_dir/$tool"
        if [ -e "$target" ]; then
            if [ ! -e "$short" ] && [ ! -L "$short" ]; then
                ln -s "$target" "$short"
            elif [ -L "$short" ]; then
                existing=$(readlink "$short")
                case "$existing" in "$program_root"/*) ln -sfn "$target" "$short";; esac
            else
                cc_warn "$short already exists; leaving it untouched (use cc-kit-$tool for the bundled tool)"
            fi
        elif [ -L "$short" ]; then
            existing=$(readlink "$short")
            case "$existing" in "$program_root"/*) rm -f "$short";; esac
        fi
    done
}

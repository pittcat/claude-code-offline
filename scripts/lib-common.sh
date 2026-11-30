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

# Print the CLI tool names exposed by a release root, one per line. Releases
# carry an explicit vendor/bundled-tools/cli-tools.txt generated at build time.
# Releases predating that file are inferred from bin/ contents excluding the
# launcher binaries, which matches every historical layout.
cc_kit_cli_tools() {
    local release_root="$1"
    local list_file="$release_root/vendor/bundled-tools/cli-tools.txt"
    local entry base
    if [ -f "$list_file" ]; then
        sed '/^[[:space:]]*$/d' "$list_file"
    elif [ -d "$release_root/bin" ]; then
        for entry in "$release_root/bin"/*; do
            [ -f "$entry" ] || continue
            base=$(basename -- "$entry")
            case "$base" in cc|claude) continue ;; esac
            printf '%s\n' "$base"
        done
    fi
}

cc_cli_tool_listed() {
    local tools="$1" tool="$2"
    printf '%s\n' "$tools" | grep -Fqx -- "$tool"
}

# Create or refresh kit-owned CLI links for tools present in the active release.
# Stable cc-kit-* names are managed by the kit. Short names are created only
# when absent, or refreshed when they already point into this kit installation.
# cc-kit-* links into this kit whose tool is no longer exposed by the active
# release are removed together with their in-kit short link, so dropping a CLI
# from a newer release cleans up on upgrade. User-owned files and external
# symlinks are left untouched.
cc_sync_kit_cli_links() {
    local program_root="$1" bin_dir="$2" force="$3"
    local tool link target short existing entry
    local tools
    tools=$(cc_kit_cli_tools "$program_root/current")
    while IFS= read -r tool; do
        [ -n "$tool" ] || continue
        printf '%s' "$tool" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]*$' || {
            printf 'ERROR: unsafe CLI tool name in release: %s\n' "$tool" >&2
            return 1
        }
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
            case "$existing" in "$program_root"/*) rm -f "$link" ;; esac
        fi

        short="$bin_dir/$tool"
        if [ -e "$target" ]; then
            if [ ! -e "$short" ] && [ ! -L "$short" ]; then
                ln -s "$target" "$short"
            elif [ -L "$short" ]; then
                existing=$(readlink "$short")
                case "$existing" in "$program_root"/*) ln -sfn "$target" "$short" ;; esac
            else
                cc_warn "$short already exists; leaving it untouched (use cc-kit-$tool for the bundled tool)"
            fi
        elif [ -L "$short" ]; then
            existing=$(readlink "$short")
            case "$existing" in "$program_root"/*) rm -f "$short" ;; esac
        fi
    done <<EOF
$tools
EOF

    # Garbage-collect cc-kit-* links into this installation whose tool the
    # active release no longer exposes (dropped component or rollback target).
    for entry in "$bin_dir"/cc-kit-*; do
        [ -L "$entry" ] || continue
        existing=$(readlink "$entry")
        case "$existing" in "$program_root"/*) ;; *) continue ;; esac
        tool=${entry##*/cc-kit-}
        cc_cli_tool_listed "$tools" "$tool" && continue
        rm -f "$entry"
        short="$bin_dir/$tool"
        if [ -L "$short" ]; then
            existing=$(readlink "$short")
            case "$existing" in "$program_root"/*) rm -f "$short" ;; esac
        fi
    done
}

# Remove every cc-kit-* link pointing into this installation along with its
# in-kit short link. Used by uninstall; user-owned files are never touched.
cc_remove_kit_cli_links() {
    local program_root="$1" bin_dir="$2"
    local entry existing tool short
    for entry in "$bin_dir"/cc-kit-*; do
        [ -L "$entry" ] || continue
        existing=$(readlink "$entry")
        case "$existing" in "$program_root"/*) ;; *) continue ;; esac
        tool=${entry##*/cc-kit-}
        rm -f "$entry"
        short="$bin_dir/$tool"
        if [ -L "$short" ]; then
            existing=$(readlink "$short")
            case "$existing" in "$program_root"/*) rm -f "$short" ;; esac
        fi
    done
}

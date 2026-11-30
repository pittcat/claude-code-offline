#!/usr/bin/env bash
set -euo pipefail
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
release_root=$(cd -- "$script_dir/.." && pwd)
. "$script_dir/lib-common.sh"

action="${1:-install}"
case "$action" in install|remove|check) ;; *) cc_die "usage: sync-bundled-tools.sh [install|remove|check]";; esac

config_home="${CC_OFFLINE_CONFIG_HOME:-$HOME/.config/cc-offline-kit}"
claude_config_dir="${CLAUDE_CONFIG_DIR:-}"
[ -n "$claude_config_dir" ] || claude_config_dir="$config_home"
skills_target_root="$claude_config_dir/skills"
claude_md="$claude_config_dir/CLAUDE.md"
state_file="$claude_config_dir/.cc-offline-kit-bundled-skills"
skills_src="$release_root/vendor/bundled-tools/skills"
manifest_file="$release_root/vendor/bundled-tools/skill-manifest.txt"
guide_file="$release_root/vendor/bundled-tools/kit-global-instructions.md"
component_manifest="$release_root/vendor/bundled-tools/component-manifest.json"
python_bin="$release_root/runtime/python/bin/python3"
[ -x "$python_bin" ] || python_bin=python3
version=$(cat "$release_root/VERSION" 2>/dev/null || printf 'unknown')

sync_claude_md() {
    local mode="$1"
    "$python_bin" - "$mode" "$claude_md" "$guide_file" <<'PY'
import os
import sys

mode, path, guide_path = sys.argv[1:]
BEGIN = '<!-- BEGIN CC-OFFLINE-KIT-TOOLS -->'
END = '<!-- END CC-OFFLINE-KIT-TOOLS -->'

try:
    with open(path, encoding='utf-8') as fh:
        text = fh.read()
except FileNotFoundError:
    text = ''

sections = []
pos = 0
while True:
    begin = text.find(BEGIN, pos)
    if begin < 0:
        break
    end_marker = text.find(END, begin + len(BEGIN))
    if end_marker < 0:
        raise SystemExit(f'corrupt cc-offline-kit section in {path}: missing end marker')
    end = end_marker + len(END)
    if text.startswith('\n', end):
        end += 1
    sections.append((begin, end))
    pos = end

pieces = []
last = 0
for begin, end in sections:
    pieces.append(text[last:begin])
    last = end
pieces.append(text[last:])

if mode == 'remove':
    if not sections:
        raise SystemExit(0)
    new_text = ''.join(pieces)
elif mode == 'install':
    with open(guide_path, encoding='utf-8') as fh:
        guide = fh.read().strip()
    block = BEGIN + '\n' + guide + '\n' + END + '\n'
    if sections:
        new_text = pieces[0] + block + ''.join(pieces[1:])
    else:
        if not text:
            sep = ''
        elif text.endswith('\n\n'):
            sep = ''
        elif text.endswith('\n'):
            sep = '\n'
        else:
            sep = '\n\n'
        new_text = text + sep + block
else:
    raise SystemExit('unknown sync mode: ' + mode)

os.makedirs(os.path.dirname(path), exist_ok=True)
if not os.path.exists(path):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, 'w', encoding='utf-8') as fh:
        fh.write(new_text)
else:
    with open(path, 'w', encoding='utf-8') as fh:
        fh.write(new_text)
PY
}

if [ "$action" = remove ]; then
    if [ -d "$skills_target_root" ]; then
        while IFS= read -r dir; do
            [ -f "$dir/.cc-offline-kit-managed" ] || continue
            rm -rf "$dir"
        done < <(find "$skills_target_root" -mindepth 1 -maxdepth 1 -type d -print 2>/dev/null | sort)
    fi
    rm -f "$state_file"
    sync_claude_md remove
    printf 'removed cc-offline-kit bundled tool entries from %s\n' "$claude_config_dir"
    exit 0
fi

[ -d "$skills_src" ] || cc_die "bundled skills missing: $skills_src"
[ -f "$manifest_file" ] || cc_die "bundled skill manifest missing: $manifest_file"
[ -f "$guide_file" ] || cc_die "bundled tool guide missing: $guide_file"
mkdir -p "$skills_target_root" "$claude_config_dir"

names_file=$(mktemp)
trap 'rm -f "$names_file"' EXIT
sed '/^[[:space:]]*$/d' "$manifest_file" | sort -u >"$names_file"
[ -s "$names_file" ] || cc_die 'bundled skill manifest is empty'

conflicts=$(mktemp)
trap 'rm -f "$names_file" "$conflicts"' EXIT
while IFS= read -r name; do
    printf '%s' "$name" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]*$' || cc_die "unsafe skill name in manifest: $name"
    target="$skills_target_root/$name"
    if [ -L "$target" ]; then
        printf '%s (symlink)\n' "$target" >>"$conflicts"
    elif [ -e "$target" ] && [ ! -f "$target/.cc-offline-kit-managed" ]; then
        printf '%s\n' "$target" >>"$conflicts"
    fi
done <"$names_file"
if [ -s "$conflicts" ]; then
    cat "$conflicts" >&2
    cc_die 'conflicting user-managed skill directories; move them aside or use a kit-specific CC_OFFLINE_CONFIG_HOME/CLAUDE_CONFIG_DIR'
fi
if [ "$action" = check ]; then
    printf 'bundled-tool target check passed for %s\n' "$claude_config_dir"
    exit 0
fi

while IFS= read -r name; do
    source_dir="$skills_src/$name"
    target="$skills_target_root/$name"
    tmp="$skills_target_root/.${name}.cc-kit-new.$$"
    backup="$skills_target_root/.${name}.cc-kit-old.$$"
    [ -d "$source_dir" ] || cc_die "bundled skill source missing: $source_dir"
    rm -rf "$tmp" "$backup"
    mkdir -p "$tmp"
    cp -a "$source_dir/." "$tmp/"
    cat >"$tmp/.cc-offline-kit-managed" <<EOF2
version=$version
source=cc-offline-kit
EOF2
    if [ -e "$target" ]; then
        mv "$target" "$backup"
    fi
    mv "$tmp" "$target"
    rm -rf "$backup"
done <"$names_file"

# Remove skills that belonged to an older/newer kit release but are not present
# in the release being synchronized. Only marker-owned directories are eligible.
if [ -d "$skills_target_root" ]; then
    while IFS= read -r dir; do
        [ -f "$dir/.cc-offline-kit-managed" ] || continue
        name=$(basename -- "$dir")
        grep -Fqx -- "$name" "$names_file" || rm -rf "$dir"
    done < <(find "$skills_target_root" -mindepth 1 -maxdepth 1 -type d -print 2>/dev/null | sort)
fi

# zg validates its immutable model artifacts in a writable per-user cache and
# then writes tokenizer metadata/completion markers there. Copy the small bundled
# code model without deleting any additional models the user may have cached.
zg_model_src="$release_root/vendor/zvec-grep/model-cache"
zg_model_dest="$config_home/zvec-grep-model-cache"
if [ -d "$zg_model_src" ]; then
    mkdir -p "$zg_model_dest"
    cp -a "$zg_model_src/." "$zg_model_dest/"
fi

{
    printf 'version=%s\n' "$version"
    printf 'claude_config_dir=%s\n' "$claude_config_dir"
    printf 'skills:\n'
    cat "$names_file"
    if [ -f "$component_manifest" ]; then printf 'component_manifest=%s\n' "$component_manifest"; fi
    if [ -d "$zg_model_src" ]; then printf 'zvec_grep_model_cache=%s\n' "$zg_model_dest"; fi
} >"$state_file"
chmod 600 "$state_file" 2>/dev/null || true
sync_claude_md install
printf 'synced %s bundled skills and global instructions into %s\n' "$(wc -l <"$names_file" | tr -d ' ')" "$claude_config_dir"

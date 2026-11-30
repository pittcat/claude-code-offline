#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/lib-common.sh
. builder/pins.env

out_dir="${1:-build/bundled-tools}"
downloads="$out_dir/downloads"
src_dir="$out_dir/src"
artifacts="$out_dir/artifacts"
mkdir -p "$downloads" "$src_dir" "$artifacts"

fetch_archive() {
    local url="$1" sha="$2" output="$3"
    if [ -f "$output" ] && [ "$(cc_sha256 "$output")" = "$sha" ]; then
        cc_info "cached verified archive: $output"
    else
        local tmp="$output.download"
        rm -f "$tmp"
        cc_download "$url" "$tmp"
        [ "$(cc_sha256 "$tmp")" = "$sha" ] || { rm -f "$tmp"; cc_die "checksum mismatch for $url"; }
        mv "$tmp" "$output"
    fi
}

extract_archive() {
    local archive="$1" target="$2"
    local tmp="$target.extract.$$"
    rm -rf "$tmp"
    mkdir -p "$tmp"
    tar -xzf "$archive" -C "$tmp" --strip-components=1
    rm -rf "$target"
    mv "$tmp" "$target"
}

copy_skill_tree() {
    local source_root="$1" collection="$2" index_tmp="$3"
    local skill source name target
    for source in "$source_root"/*; do
        [ -d "$source" ] || continue
        [ -f "$source/SKILL.md" ] || continue
        skill=$(basename -- "$source")
        name=$(python3 - "$source/SKILL.md" <<'PY'
import re, sys
text = open(sys.argv[1], encoding='utf-8', errors='replace').read()
match = re.match(r'^---\n(.*?)\n---\n', text, re.S)
if not match:
    raise SystemExit('missing frontmatter')
name = re.search(r'^name:\s*([^ \t\n]+)\s*$', match.group(1), re.M)
if not name:
    raise SystemExit('missing frontmatter name')
print(name.group(1).strip().strip('"\''))
PY
)
        [ "$name" = "$skill" ] || cc_die "skill directory/frontmatter name mismatch: $skill vs $name"
        target="$artifacts/skills/$name"
        [ ! -e "$target" ] || cc_die "duplicate bundled skill name: $name"
        mkdir -p "$target"
        cp -a "$source/." "$target/"
        printf '%s\t%s\t%s\n' "$name" "$collection" "skills/$name" >>"$index_tmp"
    done
}

# ripgrep: use the upstream static musl build so Ubuntu 20.04+ glibc differences do not matter.
rg_archive="$downloads/$RIPGREP_ASSET"
fetch_archive "$RIPGREP_URL" "$RIPGREP_SHA256" "$rg_archive"
rg_sidecar="$downloads/$RIPGREP_ASSET.sha256"
cc_download "$RIPGREP_SHA256_URL" "$rg_sidecar"
sidecar_sha=$(awk 'NR==1 {print $1}' "$rg_sidecar")
[ "$sidecar_sha" = "$RIPGREP_SHA256" ] || cc_die 'upstream ripgrep sha256 sidecar does not match pin'
extract_archive "$rg_archive" "$src_dir/ripgrep"
mkdir -p "$artifacts/bin" "$artifacts/licenses/ripgrep"
cp "$src_dir/ripgrep/rg" "$artifacts/bin/rg"
chmod 755 "$artifacts/bin/rg"
cp "$src_dir/ripgrep/COPYING" "$src_dir/ripgrep/LICENSE-MIT" "$src_dir/ripgrep/UNLICENSE" "$artifacts/licenses/ripgrep/"
file_out=$(file -L "$artifacts/bin/rg")
printf '%s' "$file_out" | grep -q 'ELF 64-bit' || cc_die "ripgrep is not ELF64: $file_out"
printf '%s' "$file_out" | grep -q 'x86-64' || cc_die "ripgrep is not x86-64: $file_out"
printf '%s' "$file_out" | grep -q 'static' || cc_die "ripgrep artifact is not static: $file_out"
rg_version_out=$("$artifacts/bin/rg" --version 2>&1 | head -n1)
printf '%s' "$rg_version_out" | grep -q "ripgrep $RIPGREP_VERSION" || cc_die "unexpected ripgrep version: $rg_version_out"

# Compound Engineering: the Claude plugin distribution is its root skills/ tree.
compound_archive="$downloads/compound-engineering-$COMPOUND_ENGINEERING_VERSION-$COMPOUND_ENGINEERING_COMMIT.tar.gz"
fetch_archive "$COMPOUND_ENGINEERING_URL" "$COMPOUND_ENGINEERING_SHA256" "$compound_archive"
extract_archive "$compound_archive" "$src_dir/compound-engineering"
[ -d "$src_dir/compound-engineering/skills" ] || cc_die 'compound-engineering archive lacks skills/'
python3 - "$src_dir/compound-engineering/.claude-plugin/plugin.json" "$COMPOUND_ENGINEERING_VERSION" <<'PY'
import json, sys
actual = json.load(open(sys.argv[1], encoding='utf-8')).get('version')
if actual != sys.argv[2]:
    raise SystemExit(f'compound-engineering version mismatch: {actual} != {sys.argv[2]}')
PY

# Effective HTML: no upstream release; the exact commit is pinned above.
effective_archive="$downloads/effective-html-$EFFECTIVE_HTML_COMMIT.tar.gz"
fetch_archive "$EFFECTIVE_HTML_URL" "$EFFECTIVE_HTML_SHA256" "$effective_archive"
extract_archive "$effective_archive" "$src_dir/effective-html"
[ -d "$src_dir/effective-html/skills" ] || cc_die 'effective-html archive lacks skills/'
python3 - "$src_dir/effective-html/.claude-plugin/plugin.json" <<'PY'
import json, sys
p = json.load(open(sys.argv[1], encoding='utf-8'))
skills = p.get('skills') or []
if len(skills) != 8 or not all(str(x).startswith('./skills/') for x in skills):
    raise SystemExit('unexpected effective-html plugin skill list')
PY

rm -rf "$artifacts/skills"
mkdir -p "$artifacts/skills" "$artifacts/licenses/compound-engineering" "$artifacts/licenses/effective-html"
index_tmp="$artifacts/.skill-index.tsv"
: >"$index_tmp"
copy_skill_tree "$src_dir/compound-engineering/skills" compound-engineering "$index_tmp"
copy_skill_tree "$src_dir/effective-html/skills" effective-html "$index_tmp"
cp "$src_dir/compound-engineering/LICENSE" "$artifacts/licenses/compound-engineering/LICENSE"
cp "$src_dir/effective-html/LICENSE" "$artifacts/licenses/effective-html/LICENSE"

cut -f1 "$index_tmp" | sort -u >"$artifacts/skill-manifest.txt"
python3 - "$index_tmp" "$artifacts/skill-index.json" "$artifacts/component-manifest.json" \
  "$COMPOUND_ENGINEERING_VERSION" "$COMPOUND_ENGINEERING_COMMIT" "$COMPOUND_ENGINEERING_URL" "$COMPOUND_ENGINEERING_SHA256" \
  "$EFFECTIVE_HTML_VERSION" "$EFFECTIVE_HTML_COMMIT" "$EFFECTIVE_HTML_URL" "$EFFECTIVE_HTML_SHA256" \
  "$RIPGREP_VERSION" "$RIPGREP_URL" "$RIPGREP_SHA256" <<'PY'
import json, sys, time
from pathlib import Path
index_tsv, skill_index_out, manifest_out = map(Path, sys.argv[1:4])
(ce_version, ce_commit, ce_url, ce_sha,
 eh_version, eh_commit, eh_url, eh_sha,
 rg_version, rg_url, rg_sha) = sys.argv[4:]
skills = []
for line in index_tsv.read_text(encoding='utf-8').splitlines():
    name, collection, path = line.split('\t')
    skill_md = index_tsv.parent / 'skills' / name / 'SKILL.md'
    frontmatter = ''
    text = skill_md.read_text(encoding='utf-8', errors='replace')
    if text.startswith('---\n'):
        frontmatter = text.split('---\n', 2)[1]
    skills.append({
        'name': name,
        'collection': collection,
        'path': path,
        'disable_model_invocation': 'disable-model-invocation: true' in frontmatter,
    })
skills.sort(key=lambda item: (item['collection'], item['name']))
counts = {}
for item in skills:
    counts[item['collection']] = counts.get(item['collection'], 0) + 1
collections = {
    'compound-engineering': {
        'version_label': 'v' + ce_version,
        'version': ce_version,
        'commit': ce_commit,
        'source_url': 'https://github.com/EveryInc/compound-engineering-plugin',
        'archive_url': ce_url,
        'archive_sha256': ce_sha,
        'license': 'MIT',
        'skill_count': counts.get('compound-engineering', 0),
    },
    'effective-html': {
        'version_label': 'commit ' + eh_commit[:7] + ' (no upstream release)',
        'version': eh_version,
        'commit': eh_commit,
        'source_url': 'https://github.com/plannotator/effective-html',
        'archive_url': eh_url,
        'archive_sha256': eh_sha,
        'license': 'MIT',
        'skill_count': counts.get('effective-html', 0),
    },
}
components = {
    'ripgrep': {
        'version': rg_version,
        'source_url': 'https://github.com/BurntSushi/ripgrep',
        'archive_url': rg_url,
        'archive_sha256': rg_sha,
        'license': 'MIT/Unlicense',
        'entrypoints': ['cc-kit-rg', 'rg inside cc sessions'],
    }
}
index = {'collections': collections, 'components': components, 'skills': skills}
skill_index_out.write_text(json.dumps(index, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
manifest = {
    'component': 'bundled-user-tools',
    'generated_at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
    'collections': collections,
    'components': components,
    'skill_count': len(skills),
    'skills': skills,
}
manifest_out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
PY
rm -f "$index_tmp"

kit_version=$(cat VERSION)
builder/generate-tool-guide.py "$artifacts/skill-index.json" "$artifacts/kit-global-instructions.md" "$kit_version"

skill_count=$(find "$artifacts/skills" -mindepth 1 -maxdepth 1 -type d | wc -l)
printf 'bundled-tools=%s skills=%s ripgrep=%s\n' "$artifacts" "$skill_count" "$rg_version_out"

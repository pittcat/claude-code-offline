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

# zvec-grep: use the upstream linux-x64-gnu npm payload. The tarball carries
# the Rust CLI, its private shared libraries, and upstream per-file checksums.
zg_archive="$downloads/$ZVEC_GREP_ASSET"
fetch_archive "$ZVEC_GREP_URL" "$ZVEC_GREP_SHA256" "$zg_archive"
zg_sha512=$(sha512sum "$zg_archive" | awk '{print $1}')
[ "$zg_sha512" = "$ZVEC_GREP_SHA512" ] || cc_die 'upstream npm sha512 integrity does not match pin'
extract_archive "$zg_archive" "$src_dir/zvec-grep"
python3 - "$src_dir/zvec-grep" "$ZVEC_GREP_VERSION" <<'PY'
import hashlib
import json
import sys
from pathlib import Path
root = Path(sys.argv[1])
expected_version = sys.argv[2]
package = json.loads((root / 'package.json').read_text(encoding='utf-8'))
if package.get('version') != expected_version:
    raise SystemExit(f"zvec-grep version mismatch: {package.get('version')} != {expected_version}")
checksums = json.loads((root / 'checksums.json').read_text(encoding='utf-8'))
for rel, meta in sorted(checksums['files'].items()):
    path = root / rel
    if not path.is_file():
        raise SystemExit(f'zvec-grep checksum file missing: {rel}')
    data = path.read_bytes()
    if len(data) != meta['bytes']:
        raise SystemExit(f'zvec-grep size mismatch: {rel}')
    if hashlib.sha256(data).hexdigest() != meta['sha256']:
        raise SystemExit(f'zvec-grep sha256 mismatch: {rel}')
PY
rm -rf "$artifacts/zvec-grep" "$artifacts/licenses/zvec-grep"
mkdir -p "$artifacts/zvec-grep" "$artifacts/licenses/zvec-grep"
cp -a "$src_dir/zvec-grep/bin" "$artifacts/zvec-grep/bin"
cp -a "$src_dir/zvec-grep/lib" "$artifacts/zvec-grep/lib"
cp "$src_dir/zvec-grep/checksums.json" "$src_dir/zvec-grep/plugins.json" "$src_dir/zvec-grep/package.json" "$src_dir/zvec-grep/README.md" "$artifacts/zvec-grep/"
cp "$src_dir/zvec-grep/LICENSE" "$artifacts/licenses/zvec-grep/LICENSE"
if [ -d "$src_dir/zvec-grep/lib/licenses" ]; then
    mkdir -p "$artifacts/licenses/zvec-grep/runtime"
    cp -a "$src_dir/zvec-grep/lib/licenses/." "$artifacts/licenses/zvec-grep/runtime/"
fi
chmod 755 "$artifacts/zvec-grep/bin/zg"
zg_file_out=$(file -L "$artifacts/zvec-grep/bin/zg")
printf '%s' "$zg_file_out" | grep -q 'ELF 64-bit' || cc_die "zvec-grep is not ELF64: $zg_file_out"
printf '%s' "$zg_file_out" | grep -q 'x86-64' || cc_die "zvec-grep is not x86-64: $zg_file_out"
if ldd "$artifacts/zvec-grep/bin/zg" 2>&1 | grep -q 'not found'; then
    ldd "$artifacts/zvec-grep/bin/zg" 1>&2 || true
    cc_die 'zvec-grep has unresolved shared libraries on the build host'
fi
zg_version_out=$("$artifacts/zvec-grep/bin/zg" --version 2>&1 | head -n1)
[ "$zg_version_out" = "$ZVEC_GREP_VERSION" ] || cc_die "unexpected zvec-grep version: $zg_version_out"

# zg otherwise downloads its embedding model on first use. Carry only the small
# code-search model required by this kit's documented workflow, in zg's exact
# cache layout; install time copies it to a writable per-user cache.
zg_model_downloads="$downloads/zvec-grep-model"
zg_model_cache="$artifacts/zvec-grep/model-cache/model2vec/$ZVEC_GREP_MODEL_CACHE_DIR/$ZVEC_GREP_MODEL_REVISION"
mkdir -p "$zg_model_downloads" "$zg_model_cache/tokenizer"
fetch_archive "$ZVEC_GREP_MODEL_SAFETENSORS_URL" "$ZVEC_GREP_MODEL_SAFETENSORS_SHA256" "$zg_model_downloads/model.safetensors"
fetch_archive "$ZVEC_GREP_MODEL_TOKENIZER_URL" "$ZVEC_GREP_MODEL_TOKENIZER_SHA256" "$zg_model_downloads/tokenizer.json"
fetch_archive "$ZVEC_GREP_MODEL_CARD_URL" "$ZVEC_GREP_MODEL_CARD_SHA256" "$zg_model_downloads/potion-code-16M-v2-README.md"
cp "$zg_model_downloads/model.safetensors" "$zg_model_cache/model.safetensors"
cp "$zg_model_downloads/tokenizer.json" "$zg_model_cache/tokenizer/tokenizer.json"
cp "$zg_model_downloads/potion-code-16M-v2-README.md" "$artifacts/licenses/zvec-grep/potion-code-16M-v2-README.md"
chmod 644 "$zg_model_cache/model.safetensors" "$zg_model_cache/tokenizer/tokenizer.json"
cp builder/zg-wrapper.sh "$artifacts/bin/zg"
chmod 755 "$artifacts/bin/zg"

# ssh-mcp: pure-Python stdio MCP server for SSH. It has no runtime dependencies,
# so the vendored src/ssh_mcp package runs directly on the bundled Python runtime
# via a small wrapper; no wheel or venv is needed on the target machine.
ssh_mcp_archive="$downloads/ssh-mcp-$SSH_MCP_COMMIT.tar.gz"
fetch_archive "$SSH_MCP_URL" "$SSH_MCP_SHA256" "$ssh_mcp_archive"
extract_archive "$ssh_mcp_archive" "$src_dir/ssh-mcp"
[ -f "$src_dir/ssh-mcp/src/ssh_mcp/server.py" ] || cc_die 'ssh-mcp archive lacks src/ssh_mcp/server.py'
python3 - "$src_dir/ssh-mcp" "$SSH_MCP_VERSION" <<'PY'
import sys
from pathlib import Path
root = Path(sys.argv[1])
expected = sys.argv[2]
text = (root / 'src/ssh_mcp/__init__.py').read_text(encoding='utf-8')
if f'__version__ = "{expected}"' not in text:
    raise SystemExit(f'ssh-mcp version mismatch: expected {expected}')
PY
rm -rf "$artifacts/ssh-mcp" "$artifacts/licenses/ssh-mcp"
mkdir -p "$artifacts/ssh-mcp" "$artifacts/licenses/ssh-mcp"
cp -a "$src_dir/ssh-mcp/src/ssh_mcp" "$artifacts/ssh-mcp/ssh_mcp"
cp "$src_dir/ssh-mcp/LICENSE" "$artifacts/licenses/ssh-mcp/LICENSE"
cp builder/ssh-mcp-wrapper.sh "$artifacts/bin/ssh-mcp"
chmod 755 "$artifacts/bin/ssh-mcp"

# Every program in artifacts/bin is exposed as a kit CLI entrypoint at install
# time (a stable cc-kit-<name> link plus an optional short link). The installed
# release carries this list so upgrades can garbage-collect links for tools
# that a newer release no longer ships. Adding or removing a CLI here is enough;
# the installer scripts need no per-tool edits.
: >"$artifacts/cli-tools.txt"
for cli_bin in "$artifacts/bin"/*; do
    [ -f "$cli_bin" ] || continue
    basename -- "$cli_bin" >>"$artifacts/cli-tools.txt"
done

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
  "$RIPGREP_VERSION" "$RIPGREP_URL" "$RIPGREP_SHA256" \
  "$ZVEC_GREP_VERSION" "$ZVEC_GREP_URL" "$ZVEC_GREP_SHA256" "$ZVEC_GREP_SHA512" \
  "$ZVEC_GREP_MODEL_REFERENCE" "$ZVEC_GREP_MODEL_REPO" "$ZVEC_GREP_MODEL_REVISION" \
  "$ZVEC_GREP_MODEL_SAFETENSORS_URL" "$ZVEC_GREP_MODEL_SAFETENSORS_SHA256" \
  "$ZVEC_GREP_MODEL_TOKENIZER_URL" "$ZVEC_GREP_MODEL_TOKENIZER_SHA256" \
  "$SSH_MCP_VERSION" "$SSH_MCP_COMMIT" "$SSH_MCP_URL" "$SSH_MCP_SHA256" <<'PY'
import json, sys, time
from pathlib import Path
index_tsv, skill_index_out, manifest_out = map(Path, sys.argv[1:4])
cli_tools = sorted(
    line for line in (index_tsv.parent / 'cli-tools.txt').read_text(encoding='utf-8').splitlines() if line.strip()
)
(ce_version, ce_commit, ce_url, ce_sha,
 eh_version, eh_commit, eh_url, eh_sha,
 rg_version, rg_url, rg_sha,
 zg_version, zg_url, zg_sha256, zg_sha512,
 zg_model_ref, zg_model_repo, zg_model_rev,
 zg_model_url, zg_model_sha,
 zg_tokenizer_url, zg_tokenizer_sha,
 ssh_mcp_version, ssh_mcp_commit, ssh_mcp_url, ssh_mcp_sha) = sys.argv[4:]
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
    },
    'zvec-grep': {
        'version': zg_version,
        'source_url': 'https://github.com/zvec-ai/zvec-grep',
        'archive_url': zg_url,
        'archive_sha256': zg_sha256,
        'archive_sha512': zg_sha512,
        'license': 'Apache-2.0',
        'entrypoints': ['cc-kit-zg', 'zg inside cc sessions'],
        'bundled_model': {
            'reference': zg_model_ref,
            'repo': zg_model_repo,
            'revision': zg_model_rev,
            'license': 'MIT (declared in upstream model card)',
            'cache_path': 'model2vec/minishlab--potion-code-16M-v2/' + zg_model_rev,
            'artifacts': {
                'model.safetensors': {'url': zg_model_url, 'sha256': zg_model_sha},
                'tokenizer/tokenizer.json': {'url': zg_tokenizer_url, 'sha256': zg_tokenizer_sha},
            },
        },
    },
    'ssh-mcp': {
        'version': ssh_mcp_version,
        'commit': ssh_mcp_commit,
        'source_url': 'https://github.com/slepp/ssh-mcp',
        'archive_url': ssh_mcp_url,
        'archive_sha256': ssh_mcp_sha,
        'license': 'MIT',
        'entrypoints': ['cc-kit-ssh-mcp', 'ssh-mcp inside cc sessions'],
    },
}
index = {'collections': collections, 'components': components, 'cli_tools': cli_tools, 'skills': skills}
skill_index_out.write_text(json.dumps(index, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
manifest = {
    'component': 'bundled-user-tools',
    'generated_at': time.strftime('%Y-%m-%dT%H:%M:%SZ', time.gmtime()),
    'collections': collections,
    'components': components,
    'cli_tools': cli_tools,
    'skill_count': len(skills),
    'skills': skills,
}
manifest_out.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
PY
rm -f "$index_tmp"

kit_version=$(cat VERSION)
builder/generate-tool-guide.py "$artifacts/skill-index.json" "$artifacts/kit-global-instructions.md" "$kit_version"

skill_count=$(find "$artifacts/skills" -mindepth 1 -maxdepth 1 -type d | wc -l)
printf 'bundled-tools=%s skills=%s ripgrep=%s zvec-grep=%s ssh-mcp=%s\n' "$artifacts" "$skill_count" "$rg_version_out" "$zg_version_out" "$SSH_MCP_VERSION"

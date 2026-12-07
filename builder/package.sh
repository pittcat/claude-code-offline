#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
. scripts/lib-common.sh
. builder/pins.env

force=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --force) force=1; shift ;;
        *) cc_die "unknown argument: $1" ;;
    esac
done

product_version=$(cat VERSION)
claude="build/claude/$CLAUDE_CODE_VERSION/claude"
python_root="build/python-runtime/python"
wheelhouse="build/wheelhouse"
bundled_tools="build/bundled-tools/artifacts"
for path in "$claude" "$python_root" "$wheelhouse" "$bundled_tools"; do
    [ -e "$path" ] || cc_die "missing build artifact: $path"
done

# Regenerate the usage guide with the version being packaged; the cached copy in
# build artifacts may have been generated for an older VERSION.
builder/generate-tool-guide.py "$bundled_tools/skill-index.json" "$bundled_tools/kit-global-instructions.md" "$product_version"

stage_parent="build/stage"
stage="$stage_parent/cc-offline-kit-linux-x86_64"
rm -rf "$stage"
mkdir -p "$stage/bin" "$stage/runtime/adapter" "$stage/adapter" "$stage/scripts" "$stage/config"

cp "$claude" "$stage/bin/claude"
cp installer/cc.sh "$stage/bin/cc"
# Every program in the bundled-tools bin directory is an exposed CLI entrypoint;
# cli-tools.txt (generated at fetch time) is the installer's source of truth for
# creating and garbage-collecting command-directory links.
cp -a "$bundled_tools/bin/." "$stage/bin/"
chmod 755 "$stage/bin/"*
mkdir -p "$stage/vendor/bundled-tools" "$stage/vendor/zvec-grep" "$stage/vendor/ssh-mcp"
cp -a "$bundled_tools/skills" "$stage/vendor/bundled-tools/skills"
cp "$bundled_tools/skill-manifest.txt" "$bundled_tools/skill-index.json" "$bundled_tools/component-manifest.json" "$bundled_tools/kit-global-instructions.md" "$bundled_tools/cli-tools.txt" "$stage/vendor/bundled-tools/"
cp -a "$bundled_tools/zvec-grep/." "$stage/vendor/zvec-grep/"
cp -a "$bundled_tools/ssh-mcp/." "$stage/vendor/ssh-mcp/"
find "$stage/vendor/ssh-mcp" -type d -name __pycache__ -exec rm -rf {} + 2>/dev/null || true
cp -a "$python_root" "$stage/runtime/python"
cp "$wheelhouse"/*.whl "$stage/runtime/"
mkdir -p "$stage/runtime/wheelhouse"
mv "$stage/runtime"/*.whl "$stage/runtime/wheelhouse/"
cp "$wheelhouse/wheelhouse-manifest.json" "$stage/runtime/wheelhouse/" 2>/dev/null || true
cp adapter/requirements-lock.txt "$stage/runtime/adapter/requirements-lock.txt"
cp adapter/config.yaml.template adapter/launch.sh adapter/healthcheck.sh "$stage/adapter/"
cp installer/*.sh "$stage/scripts/"
cp installer/configure_probe.py "$stage/scripts/"
cp scripts/*.sh "$stage/scripts/"
cp config/*.example "$stage/config/"
cp -a LICENSES "$stage/"
mkdir -p "$stage/LICENSES/bundled-tools"
cp -a "$bundled_tools/licenses/." "$stage/LICENSES/bundled-tools/"
cp -a docs "$stage/"
cp VERSION "$stage/VERSION"
cp README.md "$stage/README.txt" 2>/dev/null || printf 'cc-offline-kit\n' >"$stage/README.txt"

for name in install configure start stop restart status doctor upgrade uninstall; do
    cat >"$stage/$name.sh" <<EOF2
#!/usr/bin/env bash
set -euo pipefail
cd "\$(dirname "\$0")"
exec ./scripts/$name.sh "\$@"
EOF2
    chmod 755 "$stage/$name.sh"
done
chmod 755 "$stage/scripts"/*.sh "$stage/adapter"/*.sh

builder/generate-manifest.sh "$stage"

mkdir -p dist
package="dist/cc-offline-kit-linux-x86_64-v$product_version.tar.gz"
if [ -e "$package" ] && [ "$force" -ne 1 ]; then
    cc_die "package exists (use --force): $package"
fi
mkdir -p "$stage_parent"
tar -C "$stage_parent" --sort=name --owner=0 --group=0 --numeric-owner -czf "$package.tmp" "cc-offline-kit-linux-x86_64"
mv "$package.tmp" "$package"
package_hash=$(sha256sum "$package" | awk '{print $1}')
printf '%s  %s\n' "$package_hash" "$(basename "$package")" >"$package.sha256"
cp "$stage/manifest.json" "dist/cc-offline-kit-linux-x86_64-v$product_version.manifest.json"
printf 'package=%s\nsha256=%s\n' "$package" "$package.sha256"

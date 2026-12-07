#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="build/stage/cc-offline-kit-linux-x86_64"
[ -f "$stage/manifest.json" ] || { echo "missing staged package; run make build" >&2; exit 2; }

tmp=$(mktemp -d /tmp/cc-kit-bundled-tools.XXXXXX)
printf 'bundled-tools-test-workdir=%s\n' "$tmp"
export CC_OFFLINE_PROGRAM_ROOT="$tmp/program"
export CC_OFFLINE_CONFIG_HOME="$tmp/config"
export CC_OFFLINE_STATE_HOME="$tmp/state"
export CC_OFFLINE_BIN_DIR="$tmp/bin"
mkdir -p "$CC_OFFLINE_BIN_DIR" "$CC_OFFLINE_CONFIG_HOME"
cat >"$CC_OFFLINE_CONFIG_HOME/CLAUDE.md" <<'EOF'
# 个人指令

KEEP-THIS-USER-LINE-7f3a91
EOF

(unset CLAUDE_CONFIG_DIR; "$stage/scripts/install.sh" --user >/dev/null)

# CLI entrypoints are stable outside the release directory and independent of cwd.
[ -x "$CC_OFFLINE_BIN_DIR/cc-kit-rg" ]
rg_version=$(cd /tmp && "$CC_OFFLINE_BIN_DIR/cc-kit-rg" --version | head -n1)
printf '%s' "$rg_version" | grep -q 'ripgrep 16.0.0'
printf 'needle-line\n' >"$tmp/search-sample.txt"
(cd /tmp && "$CC_OFFLINE_BIN_DIR/cc-kit-rg" -n 'needle-line' "$tmp/search-sample.txt" | grep -q 'needle-line')
if [ -L "$CC_OFFLINE_BIN_DIR/rg" ]; then
  (cd /tmp && "$CC_OFFLINE_BIN_DIR/rg" --version | head -n1 | grep -q 'ripgrep 16.0.0')
fi
[ -x "$CC_OFFLINE_BIN_DIR/cc-kit-zg" ]
zg_version=$(cd /tmp && "$CC_OFFLINE_BIN_DIR/cc-kit-zg" --version | head -n1)
[ "$zg_version" = '0.3.1' ]
(cd /tmp && "$CC_OFFLINE_BIN_DIR/cc-kit-zg" --rg -n 'needle-line' "$tmp/search-sample.txt" | grep -q 'needle-line')
if [ -L "$CC_OFFLINE_BIN_DIR/zg" ]; then
  (cd /tmp && "$CC_OFFLINE_BIN_DIR/zg" --version | head -n1 | grep -qx '0.3.1')
fi
[ -x "$CC_OFFLINE_BIN_DIR/cc-kit-ssh-mcp" ]
ssh_mcp_out=$(
  printf '%s\n' \
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"test","version":"0"}}}' \
    '{"jsonrpc":"2.0","id":2,"method":"tools/list","params":{}}' |
    (cd /tmp && "$CC_OFFLINE_BIN_DIR/cc-kit-ssh-mcp")
)
printf '%s' "$ssh_mcp_out" | grep -q '"serverInfo":{"name":"ssh-mcp","version":"0.2.0"}'
ssh_mcp_tools=$(printf '%s' "$ssh_mcp_out" | grep -o '"name":"ssh_[a-z_]*"' | sort -u | wc -l | tr -d ' ')
[ "$ssh_mcp_tools" = 17 ]
if [ -L "$CC_OFFLINE_BIN_DIR/ssh-mcp" ]; then
  printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"t","version":"0"}}}' |
    (cd /tmp && "$CC_OFFLINE_BIN_DIR/ssh-mcp") | grep -q '"name":"ssh-mcp"'
fi
model_file="$CC_OFFLINE_CONFIG_HOME/zvec-grep-model-cache/model2vec/minishlab--potion-code-16M-v2/e9d2a44ca6a05ac6685f3b23709ea57eb7352d5b/model.safetensors"
tokenizer_file="$CC_OFFLINE_CONFIG_HOME/zvec-grep-model-cache/model2vec/minishlab--potion-code-16M-v2/e9d2a44ca6a05ac6685f3b23709ea57eb7352d5b/tokenizer/tokenizer.json"
[ -f "$model_file" ]
[ -f "$tokenizer_file" ]
mkdir -p "$tmp/zg-work"
cat >"$tmp/zg-work/main.py" <<'EOF'
def connect_database(host, port):
    return open_connection(host, port)

def open_connection(host, port):
    return (host, port)
EOF
(cd "$tmp/zg-work" && "$CC_OFFLINE_BIN_DIR/cc-kit-zg" --index >/dev/null)
(cd "$tmp/zg-work" && "$CC_OFFLINE_BIN_DIR/cc-kit-zg" 'database connection' --limit 1 | grep -q 'connect_database')

# All selected upstream skills are copied with structure, marker ownership, and executable bits.
skill_count=$(find "$CC_OFFLINE_CONFIG_HOME/skills" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')
[ "$skill_count" = 46 ]
[ -f "$CC_OFFLINE_CONFIG_HOME/skills/ce-plan/SKILL.md" ]
[ -f "$CC_OFFLINE_CONFIG_HOME/skills/html/SKILL.md" ]
[ -f "$CC_OFFLINE_CONFIG_HOME/skills/html/references/diagrams.md" ]
[ -x "$CC_OFFLINE_CONFIG_HOME/skills/ce-setup/scripts/check-health" ]
[ -f "$CC_OFFLINE_CONFIG_HOME/skills/ce-plan/.cc-offline-kit-managed" ]
[ -f "$CC_OFFLINE_CONFIG_HOME/skills/html/.cc-offline-kit-managed" ]

# The managed CLAUDE.md section is present once and preserves user content.
[ "$(grep -c 'BEGIN CC-OFFLINE-KIT-TOOLS' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md")" = 1 ]
[ "$(grep -c 'END CC-OFFLINE-KIT-TOOLS' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md")" = 1 ]
[ "$(grep -c 'KEEP-THIS-USER-LINE-7f3a91' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md")" = 1 ]
grep -q '/ce-plan' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"
grep -q '/html-prototype' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"
grep -q 'cc-kit-rg' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"
grep -q 'cc-kit-zg' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"
grep -q 'cc-kit-ssh-mcp' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"
grep -q 'Code Search Strategy' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"
grep -q 'zg discovers, rg verifies, source code proves' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md"

# Reinstall refreshes managed content without duplicating the section or user text.
(unset CLAUDE_CONFIG_DIR; "$stage/scripts/install.sh" --user >/dev/null)
[ "$(grep -c 'BEGIN CC-OFFLINE-KIT-TOOLS' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md")" = 1 ]
[ "$(grep -c 'END CC-OFFLINE-KIT-TOOLS' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md")" = 1 ]
[ "$(grep -c 'KEEP-THIS-USER-LINE-7f3a91' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md")" = 1 ]

# A pre-existing user-owned skill with the same name is never overwritten; the
# conflict is detected before a release is copied.
conflict_tmp="$tmp/conflict"
mkdir -p "$conflict_tmp/config/skills/html"
printf 'user-owned html skill\n' >"$conflict_tmp/config/skills/html/SKILL.md"
(
  unset CLAUDE_CONFIG_DIR
  export CC_OFFLINE_PROGRAM_ROOT="$conflict_tmp/program"
  export CC_OFFLINE_CONFIG_HOME="$conflict_tmp/config"
  export CC_OFFLINE_STATE_HOME="$conflict_tmp/state"
  export CC_OFFLINE_BIN_DIR="$conflict_tmp/bin"
  mkdir -p "$conflict_tmp/bin"
  set +e
  "$stage/scripts/install.sh" --user >"$conflict_tmp/out" 2>"$conflict_tmp/err"
  echo $? >"$conflict_tmp/code"
)
[ "$(cat "$conflict_tmp/code")" -ne 0 ]
grep -q 'conflicting user-managed skill' "$conflict_tmp/err"
grep -q 'user-owned html skill' "$conflict_tmp/config/skills/html/SKILL.md"
[ ! -e "$conflict_tmp/program/releases" ]

# Uninstall removes only kit-managed skill copies, kit CLI links, and the managed guide section.
"$CC_OFFLINE_PROGRAM_ROOT/current/scripts/uninstall.sh" --yes >/dev/null
[ ! -e "$CC_OFFLINE_PROGRAM_ROOT" ]
[ ! -e "$CC_OFFLINE_BIN_DIR/cc" ]
[ ! -e "$CC_OFFLINE_BIN_DIR/cc-kit-rg" ]
[ ! -e "$CC_OFFLINE_BIN_DIR/cc-kit-zg" ]
[ ! -e "$CC_OFFLINE_BIN_DIR/cc-kit-ssh-mcp" ]
[ ! -d "$CC_OFFLINE_CONFIG_HOME/skills/ce-plan" ]
[ "$(grep -c 'BEGIN CC-OFFLINE-KIT-TOOLS' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md")" = 0 ]
[ "$(grep -c 'KEEP-THIS-USER-LINE-7f3a91' "$CC_OFFLINE_CONFIG_HOME/CLAUDE.md")" = 1 ]

printf 'bundled tools install/sync/conflict/uninstall test passed\n'

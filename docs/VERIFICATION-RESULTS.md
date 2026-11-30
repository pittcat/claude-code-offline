# 验证结果（2026-11-30）

## 已通过

- 构建主机：Ubuntu 24.04、x86_64、glibc 2.39 检查通过。
- Claude Code：`2.1.310 (Claude Code)`；按官方 manifest checksum/size 校验。
- Python runtime：`Python 3.12.16`。
- Python wheelhouse：119 个 wheel；使用 bundled Python 新建 venv，`pip install --no-index --find-links` 成功，`pip check` 无 broken requirements，LiteLLM 为 `1.110.2`。
- 发布包：`dist/cc-offline-kit-linux-x86_64-v1.0.0.tar.gz`；sidecar `sha256sum --check` 通过；包内 `SHA256SUMS` 在安装 smoke test 中通过。
- 安装 smoke：用户模式安装、重复安装、非交互配置均通过；`config.env` mode 600；`adapter.yaml` 不含明文上游 key。
- 上游直连测试：basic、streaming、tool calling 对 `hs-dsv4-pro` 均通过。
- 发布包安装环境：adapter 离线 venv 创建、启动、健康检查、`cc doctor` 均通过。
- Claude Code print：`cc -p 'Reply with exactly: PONG'` 返回 `PONG`。
- 真实 agent workflow：观察到 `Bash,Read,Read,Bash,Read,Read,Read,Read,Edit,Bash`；最终 fixture 测试 `all parser tests passed`，`claude_exit=0`。
- 静态测试：`test-builder.sh`、`test-config.sh`、`test-install.sh`、`test-offline.sh` 通过。

## 已修复的复测缺陷

- `bin/cc` 经 `~/.local/bin/cc` symlink 调用时错误地把 launcher 目录当 release bin；已用 `readlink -f` 修复。
- `export A=... B="$A"` 同一语句中引用尚未生效变量导致 `NO_PROXY` unbound；已拆分为独立 export。
- 默认继承用户 Claude 配置会加载大量 MCP/plugin/customization，复测中出现请求未到达 adapter 和 API retry；launcher 现在默认隔离 `CLAUDE_CONFIG_DIR` 到 kit config home。
- 默认非必要外联已显式关闭：`DISABLE_TELEMETRY=1`、`DISABLE_ERROR_REPORTING=1`、`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`。

## 仍需发布前执行

- 在真正无公网的 Ubuntu 机器/VM 上执行完整安装验收；本机不支持 Docker，`unshare -Urn` 也不可用，因此本机只能做静态离线约束和安装路径验证。
- 完整演练升级、失败回滚、卸载（脚本已实现，但本轮未用不同版本包做端到端升级）。
- 由法务确认 Claude Code 二进制在目标分发场景下的许可/条款适用性。
- 在目标内网抓包或代理审计残余外联。

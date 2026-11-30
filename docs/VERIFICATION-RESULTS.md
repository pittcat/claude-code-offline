# 验证结果（2026-11-30）

## 发布产物

- `dist/cc-offline-kit-linux-x86_64-v1.0.0.tar.gz`：约 380MiB。
- `dist/cc-offline-kit-linux-x86_64-v1.0.0.tar.gz.sha256`：sidecar checksum。
- `dist/cc-offline-kit-linux-x86_64-v1.0.0.manifest.json`：最终 stage manifest（最新一次打包为 5282 个文件）。
- `sha256sum --check` 已通过。

## 已通过

### 构建与离线约束

- 构建主机：Ubuntu 24.04、x86_64、glibc 2.39 检查通过。
- Claude Code：`2.1.310 (Claude Code)`，按官方 manifest checksum/size 获取。
- Python runtime：`Python 3.12.16`。
- wheelhouse：119 个 wheel；新建 venv 后 `pip install --no-index --find-links` 成功，`pip check` 无 broken requirements，LiteLLM/LiteLLM proxy 为 `1.110.2`。
- `tests/test-offline-install.sh`：把 `http_proxy/https_proxy/HTTP_PROXY/HTTPS_PROXY`、`PIP_INDEX_URL`、`PIP_EXTRA_INDEX_URL`、`NPM_CONFIG_REGISTRY` 全部指向 `127.0.0.1:9` 后，仍完成安装、adapter venv 创建、启动、健康检查和停止。
- `tests/test-install-failures.sh`：包内容篡改、磁盘空间不足、非 symlink launcher 冲突均在复制 release 前失败，且不留下 `releases/` 半安装状态。
- `tests/test-security.sh`：脱敏、adapter yaml 环境引用、localhost 默认监听、remote adapter 显式开关等静态检查通过。

### 安装、配置、生命周期

- 用户模式安装、重复安装、非交互配置通过；`config.env` mode 600，`adapter.yaml` 无明文上游 key。
- `cc doctor` 检查平台、系统命令、Claude 版本、LiteLLM pin、adapter venv、config 权限、adapter 健康和上游 auth/model，全部 `ok`。
- `tests/test-upgrade-lifecycle.sh` 通过：
  - sidecar SHA256 不匹配在解包前拒绝；
  - 1.0 → 1.0 升级成功且配置保留；
  - 注入 `adapter/launch.sh` 启动失败的 1.0 触发健康检查失败、`current` 回滚到 1.0，失败 release 移到 `state/backups/failed-1.0-*`；
  - `--purge-config` 无二次确认被拒绝；普通卸载删除 program/launcher 且保留 config/state。
- 首次启动曾因 119 个 wheel 的离线安装超过 30 秒健康检查窗口失败；已把 `ADAPTER_START_TIMEOUT` 默认值提高到 300 秒，并支持 `configure.sh --start-timeout`。

### API 与 Agent

- 上游直连：basic、streaming、tool calling 对 `hs-dsv4-pro` 均通过。
- LiteLLM `/v1/messages`：streaming text、非流式 tool calling、tool result 回传、streaming tool calling 均通过。
- `tests/test-api-errors.sh`：错误上游 key 返回 401；错误模型返回 403 并列出允许模型；错误响应不回显完整 key。
- `tests/test-api-error-matrix.sh`：fake upstream 的 429、500、context_length_exceeded、400 分别映射为 429/500/400/400 的明确 HTTP 错误，且不回显上游/本地 key。
- `tests/test-timeout-mapping.sh`：慢 fake upstream 触发 LiteLLM `APITimeoutError`，Anthropic Messages 返回 HTTP 408，错误消息包含 timeout 值。LiteLLM 可能重试，端到端耗时可高于单次 timeout。
- `cc -p 'Reply with exactly: PONG'` 返回 `PONG`，退出码 0。
- `tests/test-agent-workflow.sh` 最终发布环境复测通过：Claude Code 调用 `Bash/Read/Edit`，修改 C fixture 并运行测试，最终 `all parser tests passed`，`claude_exit=0`。

### 运行时网络边界

- `tests/test-adapter-offline-env.sh` 通过：adapter 进程环境包含 `LITELLM_OFFLINE_MODE=true`、`LITELLM_LOCAL_MODEL_COST_MAP=true`，且启动日志不再尝试 `raw.githubusercontent.com` model cost map / blog / release fetch。
- adapter 保留部署环境的代理变量访问用户显式配置的上游；本机验证中直连 `172.16.10.94` 会被本地 portal 重定向，而继承的 `192.168.231:909` 代理可正常访问，因此 v1 不强制 unset 代理，也不把上游 hostname 加入 `NO_PROXY`。
- `cc` launcher 仍为 Claude → `127.0.0.1` adapter 设置 localhost `NO_PROXY`，并默认隔离 `CLAUDE_CONFIG_DIR`，关闭 telemetry/error reporting/nonessential traffic。

### 稳定性

- `tests/test-stability.sh --duration-seconds 600 --interval-seconds 60` 在最终安装环境通过：10 次迭代，`health_failures=0`，`request_failures=0`。

## 已修复的复测缺陷

- `bin/cc` 经 symlink 调用时错误地把 launcher 目录当 release bin；已用 `readlink -f` 修复。
- `export A=... B="$A"` 同一语句中引用尚未生效变量导致 `NO_PROXY` unbound；已拆分为独立 export。
- 默认继承用户 Claude 配置会加载大量 MCP/plugin/customization，可能导致启动慢或请求未到达 adapter；launcher 默认使用 `CLAUDE_CONFIG_DIR=$CC_OFFLINE_CONFIG_HOME`。
- 安装器最初在复制 release 后才检查 launcher 冲突；已提前到复制前，避免半安装状态。
- `upgrade.sh` 失败路径现在把失败 release 移到 `state/backups/failed-<version>-<timestamp>`。
- `uninstall.sh --purge-config` 现在需要 `--confirm-purge-config` 或交互输入 `DELETE-CONFIG`。
- LiteLLM 启动曾尝试拉取远程 model cost map；现在通过 offline mode/local catalog 禁止该后台外联。
- 本机代理策略变化表明“直连内网”不能作为硬编码假设；adapter 改为保留部署代理策略，同时用 offline mode 限制 LiteLLM 自身外联。

## 明确未验证或不支持

- 真正无公网的干净 Ubuntu VM/物理机完整安装；本机无 Docker，`unshare -Urn` 不可用。已用 poisoned proxy/index 的安装测试替代，但仍需目标环境复核。
- Ubuntu 20.04 最低版本、glibc 2.31 边界、root/admin 安装、多用户权限隔离未做真机矩阵。
- 1 小时连续稳定性、长上下文、上下文压缩、多用户并发、429/5xx/网络中断矩阵未完整执行；本轮已完成 10 分钟/10 次迭代稳定性 smoke，`tests/test-stability.sh` 支持 `--duration-seconds 3600` 做发布 soak。
- 图片/多模态、prompt caching、thinking 签名/回放、速率限制语义未验证。
- 本地 adapter 错误 key 仍可能返回 LiteLLM `400 no_db_connection`，不是理想 401/403；正确 key 链路不受影响。
- 目标内网抓包/代理审计、Claude Code 二进制再分发许可仍需发布负责人/法务确认。

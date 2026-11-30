# 安装、配置与生命周期

## 平台要求

v1.0 仅支持 Ubuntu x86_64、Ubuntu 20.04+、glibc 2.31+。详细系统库和命令依赖见 `docs/PLATFORM.md`。

## 解压和校验

```bash
sha256sum --check cc-offline-kit-linux-x86_64-v1.0.0.tar.gz.sha256
tar -xzf cc-offline-kit-linux-x86_64-v1.0.0.tar.gz
cd cc-offline-kit-linux-x86_64
```

安装前建议先执行平台检查：

```bash
./scripts/detect-platform.sh
./scripts/check-dependencies.sh
```

## 用户安装

```bash
./install.sh --user
```

默认位置：

- program：`~/.local/opt/cc-offline-kit`
- launcher：`~/.local/bin/cc`
- config：`~/.config/cc-offline-kit`
- state：`~/.local/state/cc-offline-kit`

安装器会校验包内 `SHA256SUMS`、平台、常用系统命令和目标盘可用空间（默认至少 1600MiB）。磁盘阈值可用 `./install.sh --user --min-disk-mb 2048` 调整。目录创建或写入失败会在复制 release 前停止。

如果 launcher 已存在且不是本工具创建的 symlink，安装会拒绝覆盖；确认后可显式使用 `--force`。

管理员模式：

```bash
sudo ./install.sh --admin
```

默认 program 为 `/opt/cc-offline-kit`，launcher 为 `/usr/local/bin/cc`，需要 root；该模式尚未在本机以 root 完成端到端验收。

## 随包 skills、CLI 与全局 CLAUDE.md

安装和升级会同步以下内容：

- 38 个 Compound Engineering skills 与 8 个 Effective HTML skills，复制到 `CLAUDE_CONFIG_DIR`（未设置时为 `CC_OFFLINE_CONFIG_HOME`，默认 `~/.config/cc-offline-kit`）下的 `skills/<name>/`。
- 命令目录中的 `cc-kit-rg` 与 `cc-kit-zg`；若 `rg`/`zg` 不存在则同时创建同名链接。已有用户自己的 `rg`/`zg` 不会被覆盖。zvec-grep 语义搜索使用安装时同步到 `zvec-grep-model-cache/` 的随包 `local/potion-code-16m-v2` 模型；只有用户明确要求时才应执行 `zg --index` 创建或重建工作区索引。
- 同一 Claude 配置目录下全局 `CLAUDE.md` 的 `<!-- BEGIN CC-OFFLINE-KIT-TOOLS -->` / `<!-- END CC-OFFLINE-KIT-TOOLS -->` 区段。文件缺失时创建；已有文件只替换本 kit 区段，区段外内容保留。重复安装不会复制出第二份。

skills 目录由 kit 托管（目录内有 `.cc-offline-kit-managed`），升级会整体替换；不要直接编辑这些副本。若目标目录已有同名用户 skill，安装会在复制 release 前拒绝，避免覆盖用户内容。卸载只删除带该标记的 skill 副本、kit CLI 链接和托管区段。

组件移除随升级生效：新 release 不再包含的 skill 目录会按标记回收，`cc-kit-*` 链接和指向本 kit 的短链接按新 release 的 `vendor/bundled-tools/cli-tools.txt` 回收，全局指引区段重新生成后不再提及该组件。组件写入配置目录的缓存和数据（如 zvec-grep 模型缓存）默认保留，需要清除时按交付说明手动删除。回滚到仍含该组件的旧 release 会恢复组件和入口。

## 配置

`configure.sh` 交互模式会先读取 API base 与 key，然后用随包 Python 探测上游 `/models`：

- 探测成功时显示编号菜单（含上游返回的上下文窗口元数据，如 `max_input_tokens`/`max_model_len`/`model_info` 嵌套字段），可输入编号或直接输入模型 id；探测失败（超时、401、格式异常）会提示原因并回退为手工输入模型名。
- 选定模型后确认上下文窗口：探测到值时回车即接受，未探测到时可直接回车跳过。确认的值会写入 `settings.json` 的 `CLAUDE_CODE_MAX_CONTEXT_TOKENS`，纠正 Claude Code 对网关别名的 200k 默认假设。
- 对 `127.0.0.1/localhost` 的上游地址，探测强制直连不经过代理；其他地址沿用部署环境代理策略。

非交互模式保持原参数并新增 `--context-tokens <n>`。重新执行 `configure.sh` 会重写 `settings.json`，手工改过的 env 需重新设置。

`settings.json` 同时写入 `"permissions":{"defaultMode":"bypassPermissions"}`：`cc` 会话默认自动执行工具调用（Bash/Edit 等）不再逐项询问。该默认值面向隔离的内网/测试环境；不要在有重要数据且无法承受误操作的环境使用。会话内仍可用 shift+tab 切换权限模式，或编辑 `settings.json` 改回 `"default"`。注意重新执行 `configure.sh` 会重写该文件。


交互式：

```bash
./configure.sh
```

非交互式：

```bash
./configure.sh --non-interactive \
  --api-base http://internal-api.example/v1 \
  --model internal-coding-model \
  --api-key-file /secure/path/upstream.key \
  --adapter-host 127.0.0.1 --adapter-port 4000 \
  --timeout 120 --start-timeout 300
```

`UPSTREAM_API_BASE` 应填 API 根（通常以 `/v1` 结束），不要填 `/chat/completions` 完整端点。

`--timeout` 写入 `UPSTREAM_TIMEOUT_SECONDS`，adapter 启动时传给 LiteLLM `--request_timeout`。`--start-timeout` 写入 `ADAPTER_START_TIMEOUT`，用于首次创建 adapter venv/离线安装依赖时的健康检查等待上限；默认 300 秒。LiteLLM 内部仍可能按其重试策略聚合多次超时，因此端到端耗时可能高于单次 timeout；错误响应应包含明确 timeout 语义。

生成的 `config.env` 是 mode 600，包含真实上游 key；`adapter.yaml` 只包含 `os.environ/UPSTREAM_API_KEY` 引用，不包含明文 key。不要把 `config.env` 复制进工单、聊天、日志或仓库。

## 生命周期

```bash
./start.sh       # 启动并等待健康检查
./status.sh      # 进程与健康状态
./stop.sh        # 优雅停止；必要时 ./stop.sh --force
./restart.sh
cc doctor        # 诊断
cc               # 启动 Claude Code
```

`start.sh` 使用 pid 文件并核对 `/proc/<pid>/cmdline`，避免误杀非 adapter 进程。日志在 `~/.local/state/cc-offline-kit/logs/adapter.log`；输出到终端前会经 `redact-secrets.sh` 处理。

`cc doctor` 会检查平台、系统命令、Claude 与 ripgrep 版本、随包 skills/全局 CLAUDE.md 同步状态、LiteLLM pin、adapter venv、config 权限、adapter 健康以及上游 auth/model。

## 升级

```bash
./upgrade.sh /path/to/cc-offline-kit-linux-x86_64-vNEW.tar.gz
```

升级会先校验 tar.gz sidecar SHA256、包内 `SHA256SUMS` 和平台；成功后保留用户配置和旧 release，并把 skills 与全局指引同步到新版本。新版本同步或启动健康检查失败时会切回旧 `current`、恢复旧版指引，把失败 release 移到 `~/.local/state/cc-offline-kit/backups/failed-<version>-<timestamp>`，并尝试重启旧版本。

注意：升级不会重写 `config.env`/`adapter.yaml`/`settings.json`。v1.4.1 起网关模型别名从 `claude-code` 改为 `kit-model`（原因见 `docs/TROUBLESHOOTING.md` 的 unrecognized model 条目）；从 ≤1.4.0 升级后需要重跑一次 `configure.sh`（参数不变）让别名和上下文窗口配置按新别名重写，然后 `stop.sh`+`start.sh` 重启适配器。

## 卸载

```bash
./uninstall.sh --yes                         # 删除 program，保留配置和状态
./uninstall.sh --yes --purge-config          # 删除配置（需二次输入 DELETE-CONFIG）
./uninstall.sh --yes --purge-config --confirm-purge-config  # 非交互删除配置
./uninstall.sh --yes --purge-state           # 同时删除日志/venv/pid
```

`--purge-config` 会删除包含 API key 的 `config.env`，必须额外确认。卸载只删除 launcher 中确实指向当前 release 的 `cc` symlink。

## 网络代理注意

adapter 保留部署环境的代理变量，用于访问用户显式配置的上游；同时启用 LiteLLM offline mode 和本地 catalog/release 数据，阻止 LiteLLM 自身后台外联。上游连通性遵循目标机器的代理/DNS/防火墙策略；`tests/test-adapter-offline-env.sh` 验证 offline guards 生效。

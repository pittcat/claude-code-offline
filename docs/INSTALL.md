# 安装、配置与生命周期

## 解压和校验

```bash
sha256sum --check cc-offline-kit-linux-x86_64-v1.0.0.tar.gz.sha256
tar -xzf cc-offline-kit-linux-x86_64-v1.0.0.tar.gz
cd cc-offline-kit-linux-x86_64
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

如果 launcher 已存在且不是本工具创建的 symlink，安装会拒绝覆盖；确认后可显式使用 `--force`。

## 配置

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
  --adapter-host 127.0.0.1 --adapter-port 4000
```

`UPSTREAM_API_BASE` 应填 API 根（通常以 `/v1` 结束），不要填 `/chat/completions` 完整端点。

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

## 升级

```bash
./upgrade.sh /path/to/cc-offline-kit-linux-x86_64-vNEW.tar.gz
```

升级保留用户配置和旧 release。新版本健康检查失败时会尝试回滚 symlink 并重启旧版本。

## 卸载

```bash
./uninstall.sh --yes                  # 删除 program，保留配置和状态
./uninstall.sh --yes --purge-config   # 同时删除配置（含 key，谨慎）
./uninstall.sh --yes --purge-state    # 同时删除日志/venv/pid
```

这些命令删除的是本工具自有目录；执行前仍应由操作者确认路径。

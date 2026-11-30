# 架构

## 构建侧

外网 Ubuntu 上，`builder/build.sh` 顺序执行：

1. `check-build-host.sh`：OS、glibc、架构、磁盘和命令检查。
2. `fetch-claude.sh`：读取官方 manifest，下载 linux-x64 Claude Code 并按 checksum/size 校验。
3. `fetch-python-runtime.sh`：下载固定 SHA256 的 python-build-standalone。
4. `prepare-wheelhouse.sh`：按 `adapter/requirements-lock.txt` 下载所有 Python wheel。
5. `verify-artifacts.sh`：用 bundled Python 创建全新 venv，严格 `--no-index --find-links` 离线安装并 `pip check`。
6. `generate-manifest.sh` / `package.sh`：复制 staging、生成 `manifest.json` 和 `SHA256SUMS`，再打包 tar.gz。

## 运行侧

安装后布局：

```text
program/releases/<version>/   不可变 release 文件
program/current -> releases/<version>
~/.config/cc-offline-kit/     用户配置，权限 700；config.env 权限 600
~/.local/state/cc-offline-kit/  pid、日志、adapter venv、升级临时文件
~/.local/bin/cc               用户启动器
```

`cc` 启动器读取 `config.env`，确保本地 adapter 健康，然后设置：

- `ANTHROPIC_BASE_URL=http://<ADAPTER_HOST>:<ADAPTER_PORT>`
- `ANTHROPIC_AUTH_TOKEN=<LOCAL_ADAPTER_KEY>`
- `ANTHROPIC_MODEL=claude-code`

并显式 unset `ANTHROPIC_API_KEY`，避免两个凭据优先级歧义。

## 协议适配

LiteLLM 配置模板使用 `model_name: claude-code`，上游是 `openai/<UPSTREAM_MODEL>`，并设置：

```yaml
use_chat_completions_url_for_anthropic_messages: true
```

该设置强制 Anthropic Messages 请求转换到 OpenAI Chat Completions，而不是 Responses API。上游 key 只通过 `os.environ/UPSTREAM_API_KEY` 间接引用，不写入 YAML。

## 升级与回滚

`upgrade.sh` 校验 tar.gz sidecar checksum 和包内 `SHA256SUMS`，停止 adapter，把新 release 放入 `releases/`，切换 `current` 后做启动健康检查；失败时恢复旧 symlink 并尝试重启旧版本。旧 release 保留。

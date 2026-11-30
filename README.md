# cc-offline-kit

`cc-offline-kit` 为 Ubuntu x86_64（Ubuntu 20.04+、glibc 2.31+）构建可离线分发的 Claude Code 部署包。构建机从官方渠道获取 Claude Code 原生二进制、Python runtime 和 LiteLLM 依赖；内网机器只执行解压、安装、配置和启动，不访问公网、npm、PyPI 或 apt。

调用链：

```text
Claude Code --(Anthropic Messages)--> local LiteLLM adapter --(OpenAI Chat Completions)--> internal model API
```

## 快速开始

构建（需要外网 Ubuntu x86_64）：

```bash
make check
make build
```

产物位于 `dist/`，包括 `cc-offline-kit-linux-x86_64-v<version>.tar.gz`、`.sha256` 和 `.manifest.json`。

内网安装：

```bash
sha256sum --check cc-offline-kit-linux-x86_64-v1.0.0.tar.gz.sha256
tar -xzf cc-offline-kit-linux-x86_64-v1.0.0.tar.gz
cd cc-offline-kit-linux-x86_64
./install.sh --user
./configure.sh   # 按提示输入内网 API base、model、key
./start.sh
cc
```

非交互配置：

```bash
./configure.sh --non-interactive \
  --api-base http://internal-api.example/v1 \
  --model internal-coding-model \
  --api-key-file /secure/path/upstream.key
```

## 当前固定版本

- Claude Code `2.1.310`
- python-build-standalone CPython `3.12.16+20261110`
- LiteLLM / litellm-proxy `1.110.2`

版本和 SHA256 位于 `builder/pins.env`；完整 Python 依赖位于 `adapter/requirements-lock.txt`。

## 文档

- `docs/ARCHITECTURE.md`：架构和目录布局
- `docs/BUILD.md`：构建与验证
- `docs/PLATFORM.md`：平台、系统库和命令依赖
- `docs/INSTALL.md`：安装、配置、升级、卸载
- `docs/API-COMPATIBILITY.md`：真实 API 兼容性证据与未验证项
- `docs/SECURITY.md`：密钥、网络和进程安全约束
- `docs/TROUBLESHOOTING.md`：故障处理
- `docs/RELEASE.md`：发布验收清单
- `docs/VERIFICATION-RESULTS.md`：实测证据、已修复缺陷和发布前剩余项

## 重要限制

1. 本仓库不复制或保存真实 API Key。
2. Adapter 默认只监听 `127.0.0.1`。
3. Claude Code 官方二进制的再分发许可必须在对外发布前确认；本项目只保存未经修改的官方二进制并保留完整校验记录。
4. 协议转换成功不代表上游模型具备完整 Claude 级代码能力；应以 `tests/test-agent-workflow.sh` 的真实修复闭环验收。
5. Adapter 保留部署环境的代理策略访问显式配置的上游，并启用 LiteLLM offline mode 阻止 LiteLLM 自身后台外联；目标机器的代理/DNS/防火墙策略决定上游可达性。

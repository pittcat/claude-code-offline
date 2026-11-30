# 构建指南

## 前置要求

- 外网 Ubuntu x86_64（推荐 20.04+；构建验证在 Ubuntu 24.04 / glibc 2.39）
- `bash`、`python3`、`tar`、`sha256sum`、`file`、`curl` 或 `wget`
- 至少 4GiB 可用磁盘

运行：

```bash
make check   # 主机检查
make fetch   # 下载固定版本组件并准备 wheelhouse
make verify  # 严格离线 venv 安装验证
make build   # 全流程构建并打包
make test    # 静态、checksum、离线安装失败模式测试（需先 build）
FORCE=1 make build  # 覆盖同名 dist tar.gz
```

## 可重复性约束

- Claude Code 版本、官方 checksum 和 size 来自上游 manifest；构建记录保存 `build/claude/<version>/metadata.json`。
- Python runtime 使用固定 release、文件名和 SHA256。
- Python 依赖使用 `adapter/requirements-lock.txt` 精确 pin，wheelhouse 逐文件记录 SHA256。
- ripgrep 使用上游 x86_64 musl 静态 release，并校验上游 `.sha256` sidecar 与 pin 一致。zvec-grep 使用 npm 官方 x86_64 glibc payload，校验 SHA256/SHA512 pin、包内 `checksums.json` 和 ELF/ldd/版本；其首次运行用 Potion Code 嵌入模型与 tokenizer 也按 Hugging Face revision 的 SHA256 pin 随包。Compound Engineering 使用 release tag 对应 commit，Effective HTML 无 release、固定 commit；两个源码 archive 均按 SHA256 pin，许可证随包复制。
- `verify-artifacts.sh` 不用公网索引安装依赖：`pip install --no-index --find-links build/wheelhouse`。
- staging 内文本文件会扫描 `sk-*` 形态秘密；`manifest.json` 与 `SHA256SUMS` 不互相包含。

## 测试分层

- `make test`：不访问内网上游的静态与失败模式测试。
- `tests/test-offline-install.sh`：所有代理/包索引指向不可达地址时，仍完成安装、adapter venv 创建、启动、健康检查和停止。
- `tests/test-upgrade-lifecycle.sh`：sidecar 校验失败、升级成功、坏版本回滚、卸载确认。
- `tests/test-bundled-tools.sh`：随包 CLI/skills 安装、zg 文本/语义索引搜索、全局 CLAUDE.md 保留与去重、同名 skill 冲突保护、卸载清理。
- `tests/test-claude-config-loading.sh`：用本地 mock Anthropic endpoint 捕获 Claude 首个请求，确认全局指令和 skills 被加载。
- `tests/test-cc-mock-session.sh`：用本地 mock OpenAI upstream 走完整 `cc -> LiteLLM adapter -> upstream` 链路，并检查随包指引/skills 到达上游请求。
- `tests/test-timeout-mapping.sh`、`tests/test-adapter-offline-env.sh`、`tests/test-stability.sh`、`tests/test-agent-workflow.sh`：需要已安装 kit；timeout/offline-env 可使用本地 fake upstream，agent 测试需要真实上游。

## 构建输出

```text
dist/cc-offline-kit-linux-x86_64-v<VERSION>.tar.gz
dist/cc-offline-kit-linux-x86_64-v<VERSION>.tar.gz.sha256
dist/cc-offline-kit-linux-x86_64-v<VERSION>.manifest.json
```

## 常见失败

- Claude checksum mismatch：删除 `build/claude/<version>/claude.download` 后重跑；若仍失败，不要打包，先核对上游 manifest。
- wheelhouse 出现非 `.whl`：说明某依赖没有二进制 wheel，不能直接离线安装；需要人工评估并更新锁文件。
- LiteLLM version mismatch：锁文件或 wheelhouse 与 `builder/pins.env` 不一致，删除 `build/wheelhouse` 后重建。

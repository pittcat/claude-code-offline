# 验证结果（2026-12-07，v1.6.0 新增 ssh-mcp MCP 服务器）

## 发布产物

- `dist/cc-offline-kit-linux-x86_64-v1.6.0.tar.gz`：459MiB，SHA256 `d7bb06787777e6b05b7900717b5f40d74154020b9a7174ba969febdfd98f96bd`（`sha256sum -c` 通过）。
- 解压到空目录后在包根执行 `bash scripts/checksum.sh verify .`：退出码 0。包内 `vendor/bundled-tools/cli-tools.txt` 内容为 `rg`/`ssh-mcp`/`zg`，与 `bin/` 实际 CLI 一致；`component-manifest.json` 含 `ssh-mcp`（0.2.0 / commit `37381dd`）与 46 个 skills 记录；`vendor/ssh-mcp/ssh_mcp/` 为纯 Python 源码且无 `__pycache__`；`LICENSES/bundled-tools/ssh-mcp/LICENSE` 随附。

## v1.6.0 变更与已通过项

变更：新增 `ssh-mcp` CLI（纯 Python stdio MCP 服务器，slepp/ssh-mcp 0.2.0，固定 commit `37381ddc68a941b62ed8557dcbb5644dc3b6c5fd`，含 v0.2.0 之后的 OpenAI tool-schema 兼容修复）。上游无 release 资产，构建侧从 codeload 固定 commit 源归档取回并校验 SHA256，将 `src/ssh_mcp` 纯源码 vendored 到 `vendor/ssh-mcp/`，用 `bin/ssh-mcp` 包装脚本以随包 Python 3.12 运行（`PYTHONDONTWRITEBYTECODE=1`）。安装/升级按 `cli-tools.txt` 自动创建 `cc-kit-ssh-mcp` 与无冲突短链接 `ssh-mcp`；全局指引新增注册方式（`claude mcp add ssh-mcp -- cc-kit-ssh-mcp`）与运行边界。组件总数 46 skills + 3 CLI。VERSION 与 COMPONENTS.md 统一推进到 1.6.0。

- 构建步骤通过：`builder/fetch-bundled-tools.sh`（46 skills，`ssh-mcp=0.2.0`）、`builder/verify-artifacts.sh`（新增 ssh-mcp stdio 冒烟：`initialize` 返回 `serverInfo {"name":"ssh-mcp","version":"0.2.0"}`，`tools/list` 返回 17 个工具：8 个执行/文件工具 + 6 个会话工具 + 3 个端口转发工具）、`builder/package.sh --force`（manifest 5847 文件）。
- `tests/test-bundled-tools.sh` 通过，新增 `cc-kit-ssh-mcp` 入口、MCP 握手 17 工具、短链接与 CLAUDE.md 指引断言，卸载回收 `cc-kit-ssh-mcp`。
- `tests/test-offline-install.sh`、`tests/test-upgrade-lifecycle.sh`、`tests/test-builder.sh`、`tests/test-offline.sh` 通过。
- 交付级验收通过：`sha256sum -c` 通过；解压后 `scripts/checksum.sh verify .` 通过；失效代理/无效端点下从 tar 包全新安装，`cc-kit-ssh-mcp`/`ssh-mcp` 链接创建，从独立目录完成 MCP 握手 17 工具；全局 CLAUDE.md 区段同步一次、用户原文保留。

## 未验证/边界

- 断网验收沿用失效代理/无效端点测试，未在真正无路由的网络命名空间或虚拟机中复测，按任务规则标为未验证。
- 未使用真实远程主机执行 `ssh_exec` 等端到端 SSH 操作（本机无可用目标）；已验证服务器启动、初始化协商与 17 个工具 schema 注册。真实 SSH/`rsync`/`tmux` 依赖目标机与本机 OpenSSH，属于目标机配置，不在包内。
- 本组件为纯 Python（3.10+），随包 Python 3.12.16 满足要求；Ubuntu 20.04/glibc 2.31 实机复测依旧未做。

# 验证结果（2026-11-30，v1.5.0 CLI 入口生命周期 declarative 化）

## 发布产物

- `dist/cc-offline-kit-linux-x86_64-v1.5.0.tar.gz`：459MiB，SHA256 `c29c054889d89d5f50c36cf782f3b608d8af52aed7c561b373a83cf2a4623f19`（`sha256sum -c` 通过）。
- 解压到空目录后在包根执行 `bash scripts/checksum.sh verify .`：退出码 0。包内 `vendor/bundled-tools/cli-tools.txt` 内容为 `rg`/`zg`，与 `bin/` 实际 CLI 一致；`component-manifest.json` 含 `cli_tools: [rg, zg]` 与 46 个 skills 记录。

## v1.5.0 变更与已通过项

变更：CLI 命令入口改为 declarative 管理。构建期从 bundled-tools bin 目录生成 `cli-tools.txt` 随包携带；安装/升级/回滚按生效 release 的该清单创建 `cc-kit-*` 与短链接，并回收不在清单内、指向本 kit 的失效链接；卸载按扫描回收全部 kit CLI 链接。新增或移除 CLI 不再需要编辑 `installer/`/`scripts/` 硬编码。组件清单不变（46 skills + ripgrep + zvec-grep）。`package-for-intranet` skill 增加移除组件章节，AGENTS.md 增加组件生命周期要求。

- `make build` 通过；`make verify` 通过，新增 `cli-tools.txt` 与 bin 目录一致性校验（输出 `cli tools: rg zg`）。
- `tests/test-upgrade-lifecycle.sh` 通过，新增场景：安装含 zg 旧版后升级到移除 zg 的变体 release，`cc-kit-zg`/`zg` 链接被回收而 `cc-kit-rg` 保留可用；坏版本回滚后 `cc-kit-zg` 不复活、指引与生效版本一致；卸载后 `cc-kit-rg`/`rg` 链接一并清除。
- legacy fallback 手动验证通过：无 `cli-tools.txt` 的旧 release 布局从 `bin/` 推断工具清单（排除 `cc`/`claude`），不在清单的 `cc-kit-zg`/`zg` 链接被回收，`rg` 链接保留。
- `make test` 通过；`tests/test-offline-install.sh` 通过（失效代理/无效端点下离线安装与首次 zg 索引/搜索正常）。

## 未验证/边界

- 断网验收沿用失效代理/无效端点测试，未在真正无路由的网络命名空间或虚拟机中复测，按任务规则标为未验证。
- 本变更不改组件内容，v1.4.0 的平台兼容性（glibc/GLIBCXX）与上游校验结论继续有效；Ubuntu 20.04 实机复测仍为未验证。
- 组件移除的完整端到端（真实从构建侧删除一个组件并重打包）以 lifecycle 测试的合成 drop-zg 变体覆盖；未单独执行一次真实组件移除发版。

# 验证结果（2026-11-30，v1.4.1 网关别名修复与 CLI 通用化）

## 发布产物

- `dist/cc-offline-kit-linux-x86_64-v1.4.1.tar.gz`：460MiB，SHA256 `e9263f04e4ea769a0e5e10c4ff7ff786c31df65d81fa5fc6cbe441abdf6c3006`（`sha256sum -c` 通过）。
- 解压后 `bash scripts/checksum.sh verify .` 通过；`adapter/config.yaml.template` 为 `model_name: kit-model`；`vendor/bundled-tools/cli-tools.txt` 含 `rg`/`zg`。

## v1.4.1 变更与已通过项

变更一：网关模型别名从 `claude-code` 改为 `kit-model`。根因：按官方 model-config 文档，`CLAUDE_CODE_MAX_CONTEXT_TOKENS` 对 `claude-` 前缀的未识别 ID 需要 Claude Code v2.1.324+ 才生效，而 kit 打包 2.1.310，导致 v1.4.0 目标机上 `Model "claude-code" isn't recognized · context assumed to be 200k` 警告持续、auto-compact 按 200k 提前压缩。改为非 `claude-` 前缀别名后该变量在任何版本直接生效。**用户已在目标机（~/company_dev/3601p/bes-nuttx 会话）实测确认警告消除、问题修复**。

变更二（用户主导）：CLI 入口通用化——release 携带 `vendor/bundled-tools/cli-tools.txt` 作为安装/升级链接管理的唯一事实来源；`cc-kit-*` 与短链接按活跃 release 创建、刷新和垃圾回收，卸载统一走 `cc_remove_kit_cli_links`；`doctor.sh` 按清单逐个检查。

- `make build` / `make test` 通过；`tests/test-cc-mock-session.sh`、`tests/test-upgrade-lifecycle.sh`、`tests/test-offline-install.sh` 全部通过（含失效代理下 zg 首次索引与语义搜索）。
- 新增回归断言：`tests/test-config.sh` 机械检查模板别名不得以 `claude-` 开头；`tests/test-config-menu.sh` 断言 `ANTHROPIC_MODEL=kit-model`。
- `docs/TROUBLESHOOTING.md` 的 unrecognized model 条目更新为真实根因与版本门槛；`docs/INSTALL.md` 升级节说明 ≤1.4.0 升级后需重跑一次 `configure.sh` 并重启适配器以迁移别名。

## 未验证/边界

- 升级路径不会自动重写既有 `config.env`/`adapter.yaml`/`settings.json`；≤1.4.0 升级用户必须重跑 `configure.sh`（已写入文档），未做自动迁移。
- 断网验收仍用失效代理/无效端点方式；真正无路由网络命名空间验证依旧未做。
- Ubuntu 20.04/glibc 2.31 实机复测依旧未做。

# 验证结果（2026-11-30，v1.4.0 zvec-grep 与本地代码搜索模型）

## 发布产物

- `dist/cc-offline-kit-linux-x86_64-v1.4.0.tar.gz`：459MiB，SHA256 `266cc9b698e92304dc7764b3d6f780d67159ae0f326fa241adb2f4fc0ed38a6c`（`sha256sum -c` 通过）。
- 解压到空目录后在包根执行 `bash scripts/checksum.sh verify .`：退出码 0。包内 `bin/zg`、`vendor/zvec-grep/`、Potion Code `model.safetensors` 与 `tokenizer/tokenizer.json`、46 个 skills 及 Code Search Strategy 指引齐全；`component-manifest.json` 含 ripgrep 与 zvec-grep 组件记录。

## v1.4.0 变更与已通过项

变更：新增 zvec-grep `0.3.1` x86_64 glibc 官方 npm payload、随包 `local/potion-code-16m-v2` CPU/direct 嵌入模型（revision `e9d2a44ca6a05ac6685f3b23709ea57eb7352d5b`）、`cc-kit-zg`/可选 `zg` 命令入口、安装时模型缓存同步，以及用户给定的 zg/rg Code Search Strategy 全局指引。kit 版本升为 `1.4.0`。

- `make build` 通过；`make verify` 通过（Claude 2.1.310、Python 3.12.16、ripgrep 16.0.0、zvec-grep 0.3.1、46 skills、119 wheels）。
- 上游校验通过：zvec-grep archive SHA256+SHA512 pin、包内 `checksums.json` 全量文件摘要、ELF/ldd/版本检查；模型与 tokenizer 按 Hugging Face revision SHA256 pin。
- `tests/test-bundled-tools.sh` 通过：安装入口、版本、`--rg` 文本搜索、首次 `--index` 后语义查询返回 `connect_database`、模型缓存同步、重装去重、用户 skill 冲突保护和卸载清理。
- `tests/test-offline-install.sh` 通过：在安装及首次 zg 索引/搜索期间设置失效代理与无效 pip/npm 端点，语义搜索仍返回 `connect_database`；证明随包模型文件足以完成首次运行，不再额外下载 `tokenizer_config.json` 或模型。
- `make test` 通过；`tests/test-cc-mock-session.sh` 通过；`tests/test-upgrade-lifecycle.sh` 通过（升级会重建缺失的 `cc-kit-zg`/`zg` 入口；坏版本回滚后恢复生效版本指引）。全局 CLAUDE.md 首轮请求断言包含 `cc-kit-zg` 和核心原则 `zg discovers, rg verifies, source code proves`。
- 命令入口设计：`cc-kit-zg` 为稳定入口；无冲突时另建 `zg`。已有用户自己的 `zg` 不覆盖。`cc` 会话通过 release `bin/` 前置 PATH 优先解析随包入口；包装脚本用 `readlink -f` 定位真实 payload，并默认 `ZVEC_GREP_MODEL_CACHE`、`ZVEC_GREP_EMBEDDING=local/potion-code-16m-v2`、`ZVEC_GREP_MODE=direct`、`ZVEC_GREP_DEVICE=cpu`。

## 未验证/边界

- 本次断网验收使用仓库既有的失效代理/无效端点测试；未在真正无路由的网络命名空间或虚拟机中复测，按任务规则标为未验证。
- zvec-grep 二进制目标 glibc 2.28、项目目标 glibc 2.31+；本机 Ubuntu 24.04/glibc 2.39 已运行。未在 Ubuntu 20.04/glibc 2.31 实机复测；其动态依赖还引用 `GLIBCXX_3.4.25`（见 `docs/PLATFORM.md`）。
- CUDA 插件、其他嵌入模型和远程 embedding 不随包提供；用户显式使用这些功能时需现场提供可达下载源或内网 embedding 服务。
- 逐个 skill 的真实 Claude 端到端调用和真实内网模型 API 验收仍沿用既有未验证声明。

# 验证结果（2026-11-30，v1.3.0 默认 bypassPermissions）

## 发布产物

- `dist/cc-offline-kit-linux-x86_64-v1.3.0.tar.gz`：SHA256 `e9bfefae628951b21582b0a8b036b6bf87f20d0c6b64aa1e619abe170533cc80`（`sha256sum -c` 通过）。
- 解压后 `bash scripts/checksum.sh verify .` 通过；指引版本标记 `kit 版本：1.3.0`。

## v1.3.0 变更与已通过项

变更：`configure.sh` 生成的 `settings.json` 增加 `"permissions":{"defaultMode":"bypassPermissions"}`，`cc` 会话默认自动执行工具调用不再逐项询问（面向隔离内网/测试环境）。

- `tests/test-bypass-permissions.sh` 通过：mock Anthropic endpoint 首轮返回 Bash tool_use。bypass 配置下副作用文件被真实创建（无需任何人工确认，退出码 0）；对照组 default 模式下同一 tool_use 未执行，证明文件生效的是该设置本身。
- `tests/test-config-menu.sh` 增加 settings.json permissions 断言，全部通过。
- 回归：离线安装、bundled-tools、升级/回滚生命周期通过；生命周期测试版本号改为按 stage VERSION 动态计算（消除每次发版的手工修改）。

## 风险提示

bypassPermissions 下 Claude 可在无确认情况下执行任意 shell 命令和文件修改，仅应在隔离 Docker/VM/专用测试环境使用。会话内可用 shift+tab 临时切换权限模式，或编辑 `settings.json` 改回 `"default"`。

# 验证结果（2026-11-30，v1.2.0 交互式配置）

## 发布产物

- `dist/cc-offline-kit-linux-x86_64-v1.2.0.tar.gz`：SHA256 `5375b5c76574f1f4d9896dc2478fe8391f1ebbe781b65bf2ab741b07d5a39d8c`（`sha256sum -c` 通过）。
- 解压后在包根 `bash scripts/checksum.sh verify .` 通过；`VERSION=1.2.0`；随包指引版本标记同步为 `kit 版本：1.2.0`；46 个 skills、`scripts/configure_probe.py` 齐全。

## v1.2.0 变更与已通过项

变更：交互式 `configure.sh` 在读取 API base 与 key 后用 `installer/configure_probe.py` 探测上游 `/models`，以编号菜单选择模型（支持直接输入自定义 id），并按探测元数据（`max_input_tokens`/`max_model_len`/`model_info` 嵌套等）建议上下文窗口；确认值写入 `settings.json` 的 `CLAUDE_CODE_MAX_CONTEXT_TOKENS`，纠正网关别名被 Claude Code 默认假设 200k 的问题。非交互模式新增 `--context-tokens`。`builder/package.sh` 现在每次打包都用当前 VERSION 重新生成随包指引（修复单独运行 package.sh 时指引版本滞留旧版的缺陷）。

- `tests/test-config-menu.sh` 通过：编号选择+探测窗口接受、无元数据模型手工输入窗口、嵌套 `model_info` 元数据解析、自定义模型 id、探测失败回退手工输入、`--context-tokens` 写入、非法值拒绝，共 7 个场景。
- 代理环境边界：本机 shell 设有 `http_proxy`，初版探测把 localhost 请求误发代理导致 `RemoteDisconnected`；已修复为 `127.0.0.1/localhost/::1` 强制直连，其他地址保留部署代理策略，并将探测异常兜底为手工输入（probe 永不崩溃配置流程）。
- v1.2.0 回归：`tests/test-offline-install.sh`、`tests/test-bundled-tools.sh`、`tests/test-upgrade-lifecycle.sh`（1.2.0→1.3.0 升级、1.4.0 坏版本回滚后指引恢复 1.3.0）全部通过。

## 未验证

- 真实上游 `/models` 是否返回上下文元数据未知（内网网关实现差异）；未返回时菜单不显示窗口值，由用户手工输入，行为已按此路径验证。
- 真机断网安装与逐个 skill 端到端调用仍沿用 v1.1.0 节的未验证声明。

# 验证结果（2026-11-30，v1.1.0 随包工具增发）

## 发布产物

- `dist/cc-offline-kit-linux-x86_64-v1.1.0.tar.gz`：384MiB，5803 个文件。
- SHA256：`2bfd2c543013b1b10c43343f83da0bab4b5dd05ff24564ead411c6bc2b6c3b1c`（`sha256sum -c` 通过）。
- `dist/cc-offline-kit-linux-x86_64-v1.1.0.manifest.json`：最终 stage manifest。
- 解压到空目录后在包根执行 `bash scripts/checksum.sh verify .`：退出码 0。

## 随包组件版本与来源

| 组件 | 版本 | 来源固定方式 | archive SHA256 |
| --- | --- | --- | --- |
| ripgrep | 16.0.0 | 官方 release `ripgrep-16.0.0-x86_64-unknown-linux-musl.tar.gz`（静态 musl，+pcre2） | `54268ab4…bd29fd0` |
| compound-engineering | 3.39.0 | release tag 无资产，固定 commit `bea80fce`，codeload tar.gz | `4154afec…80de9bf3` |
| effective-html | 0.0.0-git.5ce160a | 上游无 release，固定 commit `5ce160a3`，codeload tar.gz | `1f0c6dfd…3300cf` |

- 三者许可证（MIT / MIT / MIT+Unlicense）已随包复制到 `LICENSES/bundled-tools/`。
- 完整 source/commit/SHA256 记录在包内 `vendor/bundled-tools/component-manifest.json`。

## v1.1.0 新增已通过项

- `tests/test-bundled-tools.sh` 通过：安装后 46 个 skills（38 compound-engineering + 8 effective-html）全部同步到隔离配置目录并带 `.cc-offline-kit-managed` 标记；脚本执行权限保留（`ce-setup/scripts/check-health` 为 executable）；用户预置 `CLAUDE.md` 行保留；重复安装 BEGIN/END 区段各只有 1 份；同名用户 skill 冲突在复制 release 前拒绝且不产生 `releases/` 半安装状态；卸载只删除 kit 托管 skills、`cc-kit-rg`/`rg` 链接和托管区段。
- `tests/test-claude-config-loading.sh` 通过：隔离 HOME/配置目录下，用本地 mock Anthropic endpoint 捕获 Claude 首个 `/v1/messages` 请求，唯一全局标记、`cc-kit-rg` 指引内容、`ce-plan`、`html-prototype` 等 skills 均出现在请求中。
- `tests/test-cc-mock-session.sh` 通过：隔离环境安装后配置 mock OpenAI upstream，完整走 `cc launcher -> LiteLLM adapter -> upstream` 链路，返回 `DONE` 退出码 0；上游请求捕获中确认全局唯一标记、`cc-kit-rg` 和随包 skills 到达转换后的请求。
- `tests/test-upgrade-lifecycle.sh` 通过（1.1.0 -> 1.2.0 -> 1.3.0 坏版本）：升级成功后 `current` 切换且全局 `CLAUDE.md` 指引更新为 `kit 版本：1.2.0`；坏版本健康检查失败后回滚到 1.2.0，指引恢复为 1.2.0 且不残留 1.3.0 指引；失败 release 移入 `state/backups/failed-1.3.0-*`。
- `tests/test-offline-install.sh` 通过：poisoned proxy/index 下 v1.1.0 安装、adapter venv 创建、启动、健康检查、停止全部成功。
- `make test` 全部通过（builder/config/offline/security/install-failures/bundled-tools/claude-config-loading）。
- 随包 `rg` 功能抽查：匹配退出码 0 输出正确行号，无匹配退出码 1，`--pcre2` lookbehind 可用；`rg` 为静态 musl 二进制，不依赖目标机 glibc 之外的系统库。
- 安装命令目录提供 `cc-kit-rg` 稳定入口；无冲突时同时提供 `rg`；已有用户 `rg` 不被覆盖（仅警告）。`cc` 会话内把随包 `rg` 与 Python 置于 PATH 前部。

## 外部服务边界（影响具体操作）

- 离线可用：ripgrep 全部功能；Effective HTML 8 个 skills 的单文件 HTML 生成；compound-engineering 中本地规划/审查/重写类工作流。
- 需要目标机可达服务或本机工具：compound-engineering 的 PR/Issue 操作需要 `gh` 与可达 GitHub/GHE；Slack、Proof、Riffrec、浏览器 QA、Xcode 相关 skills 需要对应服务/平台；跨模型评审需要对应模型端点。
- `git`、项目测试命令、编译器由被操作项目提供，不随包。
- effective-html 文档提到的可选 `npm install -g @plannotator/tot`（分享 HTML）未随包，属公网/npm 可选操作，不影响离线生成。
- 部分上游 skills 带 `disable-model-invocation`（如 `ce-polish`、`ce-dogfood`、`wtf`、`one-pager` 等 11 个），不会自动触发，需显式 `/skill-name` 调用；指引中已逐项标注。

## 明确未验证

- 真正无公网的干净 Ubuntu VM/物理机完整安装：本机无 Docker/可用 user namespace，以上均为 poisoned proxy/index 测试，不等价断网；需目标环境复核。
- Ubuntu 20.04/glibc 2.31 最低边界真机、root/admin 安装、多用户隔离未做矩阵。
- 在目标内网 Claude 会话中逐一显式调用 46 个 skills 的端到端行为；本轮验证了加载、指引注入、代表性 skill 名称到达 API 请求和 CLI 功能，未逐个执行 skill 工作流。
- `test-claude-config-loading` 捕获中观察到宿主机既有 `dataviz` skill 混入列表，说明 Claude 可能聚合 `CLAUDE_CONFIG_DIR` 之外的用户级 skill 来源；不影响本 kit 断言，但同名 skill 冲突时的加载优先级未验证。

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

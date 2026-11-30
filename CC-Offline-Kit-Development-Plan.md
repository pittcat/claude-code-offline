# CC Offline Kit：Claude Code 内网离线部署工具开发计划

> 项目代号：`cc-offline-kit`\
> 文档版本：1.0\
> 日期：2026-11-30\
> 目标平台：Ubuntu x86_64\
> 部署范围：个人单机 + 团队多机分发\
> 上游模型接口：OpenAI Chat Completions API

------------------------------------------------------------------------

## 1. 项目目标

构建一套可重复构建、可验证、可离线分发的 Claude Code 部署工具包。

在外网 Ubuntu 上完成官方 Claude Code
发行产物获取、依赖准备、完整性校验、打包和测试；将生成的压缩包传入内网
Ubuntu 后，用户只需解压、运行安装脚本、配置内网 API URL / Key /
模型名称，即可启动 Claude Code。

### 1.1 最终用户体验

``` bash
tar -xzf cc-offline-kit-linux-x86_64-v1.0.0.tar.gz
cd cc-offline-kit
./install.sh
./configure.sh
cc
```

安装和运行不依赖公网。Claude Code 仍需通过内网网络访问模型 API。

### 1.2 项目目标

-   在外网 Ubuntu 一键构建离线发布包。
-   支持 Ubuntu x86_64，明确最低系统版本和 glibc 要求。
-   将 Claude Code 官方 Linux x86_64 发行产物纳入离线包。
-   将协议适配器及其运行依赖纳入离线包。
-   支持 OpenAI Chat Completions API 作为上游模型接口。
-   支持交互式和非交互式配置。
-   支持个人安装和多台机器分发。
-   支持诊断、升级、回滚和卸载。
-   提供可重复执行的自动化测试和发布清单。

### 1.3 非目标

第一版不负责：

-   自行训练或部署大模型。
-   将 OpenAI Chat Completions API 直接伪装成 Anthropic
    API，而不经过兼容层。
-   保证任意 OpenAI-compatible 服务都能完整支持 Claude Code。
-   提供团队统一账号、权限、计费和审计平台。
-   支持 Windows、macOS、ARM64。
-   修改或重新打包 Claude Code 的内部实现。
-   绕过 Claude Code 或模型服务的授权、访问控制和使用限制。

------------------------------------------------------------------------

## 2. 核心技术前提与风险

### 2.1 API 协议转换是项目的首要风险

Claude Code 使用 Anthropic Messages API 语义；当前内网服务提供 OpenAI
Chat Completions API。二者不是只修改 URL 就能互通的接口。

目标调用链：

``` text
Claude Code
    |
    | Anthropic Messages API
    v
Protocol Adapter
    |
    | OpenAI Chat Completions API
    v
内网模型服务
```

必须验证的转换能力：

  能力                          优先级 验收重点
  --------------------------- -------- ------------------------------------------
  普通消息与 System Prompt          P0 角色和消息顺序正确
  Streaming / SSE                   P0 增量内容、结束事件和错误处理正确
  Tool Calling                      P0 工具定义、工具调用参数和工具结果往返正确
  多轮对话                          P0 Tool Call ID、消息顺序和上下文连续
  错误映射                          P0 401、403、429、5xx、超时能正确呈现
  上下文限制                        P0 超限时有明确错误，不静默破坏消息
  图片输入                          P1 若模型和网关支持，验证图片转换
  Usage / Token 统计                P1 用量字段可用或明确标注不可用
  Thinking / 扩展内容               P2 验证是否支持及其语义损失
  Prompt Caching 等专有能力         P2 不支持时明确降级，不伪造支持

**协议转换成功不等于模型能力兼容。**
模型还必须具备稳定的指令遵循、工具调用、参数生成、长上下文和代码任务能力。

### 2.2 适配器选型

首选先评估 LiteLLM Proxy 的 Anthropic Messages API
兼容能力，将请求转换为 OpenAI Chat Completions API。

参考：

-   LiteLLM：<https://github.com/BerriAI/litellm>
-   LiteLLM Claude Code
    集成：<https://docs.litellm.ai/docs/proxy/client_setup/claude_code>
-   LiteLLM
    支持的端点：<https://docs.litellm.ai/docs/supported_endpoints>
-   Claude Code
    第三方集成：<https://code.claude.com/docs/en/third-party-integrations>

选型原则：

1.  先用真实内网模型完成 P0 PoC。
2.  优先使用成熟适配器，不在第一版自研完整协议转换器。
3.  固定适配器版本及其依赖。
4.  对适配器不能支持的 Claude Code 能力建立明确限制清单。
5.  如果 LiteLLM 无法满足关键能力，再评估其他适配器或开发专用转换服务。

### 2.3 上游 API 配置约定

配置项至少包括：

-   `UPSTREAM_API_BASE`：OpenAI-compatible API 根地址，通常为 `/v1`
    层级，具体按上游服务要求确定。
-   `UPSTREAM_API_KEY`：内网 API Key。
-   `UPSTREAM_MODEL`：上游模型标识。
-   `ADAPTER_HOST`：本地监听地址，默认 `127.0.0.1`。
-   `ADAPTER_PORT`：本地监听端口，默认 `4000`。
-   `LOCAL_ADAPTER_KEY`：Claude Code 到本地适配器的独立认证密钥。

不要把 `/v1/chat/completions` 机械地填入适配器的
`api_base`；应按所选适配器的配置规范填写 API 根地址，避免路径重复。

Claude Code 侧使用 Anthropic
兼容端点及其支持的认证环境变量。具体变量名称、优先级和模型配置必须以目标
Claude Code 版本的官方文档为准，并通过测试确认。不得假定
`ANTHROPIC_AUTH_TOKEN` 与 `ANTHROPIC_API_KEY` 可互换。

------------------------------------------------------------------------

## 3. 总体架构

### 3.1 组件划分

``` text
外网 Ubuntu
┌──────────────────────────────────────────────┐
│ Builder                                      │
│  ├── 获取 Claude Code 官方发行产物            │
│  ├── 获取适配器及离线依赖                     │
│  ├── 生成配置模板和安装脚本                   │
│  ├── 生成 manifest / SHA256SUMS              │
│  └── 在隔离环境执行构建验证                   │
└──────────────────────┬───────────────────────┘
                       │ 离线压缩包
                       ▼
内网 Ubuntu
┌──────────────────────────────────────────────┐
│ Installer                                    │
│  ├── 平台和依赖检查                           │
│  ├── 安装 Claude Code                         │
│  ├── 安装适配器运行环境                       │
│  ├── 写入用户配置                             │
│  ├── 启停适配器                               │
│  └── 诊断、升级、回滚、卸载                   │
│                                              │
│ Claude Code ── Anthropic API ── Adapter      │
│                                  │           │
└──────────────────────────────────┼───────────┘
                                   │ OpenAI API
                                   ▼
                              内网模型服务
```

### 3.2 设计原则

-   **构建与安装分离**：外网负责准备依赖，内网只执行离线安装。
-   **版本固定**：Claude Code、适配器、Python 及依赖均记录精确版本。
-   **配置与程序分离**：升级程序不覆盖用户配置。
-   **最小权限**：个人安装不要求 root；团队安装由管理员部署程序。
-   **默认本地监听**：个人模式的适配器默认只监听 `127.0.0.1`。
-   **可验证发布**：每个包都有 manifest、校验和及构建记录。
-   **失败可回滚**：升级失败不破坏上一个可用版本。
-   **不依赖公网**：安装、启动、诊断和升级均不要求外网。

------------------------------------------------------------------------

## 4. 仓库目录结构

``` text
cc-offline-kit/
├── README.md
├── VERSION
├── Makefile
├── LICENSES/
│
├── builder/
│   ├── build.sh
│   ├── check-build-host.sh
│   ├── fetch-claude.sh
│   ├── fetch-adapter.sh
│   ├── fetch-python-runtime.sh
│   ├── prepare-wheelhouse.sh
│   ├── verify-artifacts.sh
│   ├── generate-manifest.sh
│   └── package.sh
│
├── installer/
│   ├── install.sh
│   ├── configure.sh
│   ├── start.sh
│   ├── stop.sh
│   ├── restart.sh
│   ├── status.sh
│   ├── doctor.sh
│   ├── upgrade.sh
│   └── uninstall.sh
│
├── adapter/
│   ├── config.yaml.template
│   ├── launch.sh
│   └── healthcheck.sh
│
├── config/
│   ├── env.example
│   ├── settings.json.example
│   └── models.yaml.example
│
├── scripts/
│   ├── detect-platform.sh
│   ├── check-dependencies.sh
│   ├── configure-path.sh
│   ├── backup.sh
│   ├── checksum.sh
│   └── redact-secrets.sh
│
├── tests/
│   ├── test-builder.sh
│   ├── test-install.sh
│   ├── test-config.sh
│   ├── test-api-basic.sh
│   ├── test-streaming.sh
│   ├── test-tool-calling.sh
│   ├── test-agent-workflow.sh
│   ├── test-offline.sh
│   └── fixtures/
│
├── docs/
│   ├── ARCHITECTURE.md
│   ├── BUILD.md
│   ├── INSTALL.md
│   ├── API-COMPATIBILITY.md
│   ├── SECURITY.md
│   ├── RELEASE.md
│   └── TROUBLESHOOTING.md
│
└── dist/
    └── .gitkeep
```

`dist/` 中的发布包由构建流程生成，不提交大型二进制文件到 Git。

------------------------------------------------------------------------

## 5. 发布包结构

建议第一版采用一个自包含目录结构，但不要求所有运行时都必须是单个静态二进制。

``` text
cc-offline-kit-linux-x86_64/
├── bin/
│   ├── claude
│   └── cc
│
├── runtime/
│   ├── python/
│   ├── adapter/
│   └── wheelhouse/
│
├── adapter/
│   ├── config.yaml.template
│   └── launch.sh
│
├── scripts/
│   ├── install.sh
│   ├── configure.sh
│   ├── start.sh
│   ├── stop.sh
│   ├── status.sh
│   ├── doctor.sh
│   ├── upgrade.sh
│   └── uninstall.sh
│
├── config/
│   ├── env.example
│   └── settings.json.example
│
├── manifest.json
├── SHA256SUMS
└── README.txt
```

最终发布文件：

``` text
dist/
├── cc-offline-kit-linux-x86_64-v1.0.0.tar.gz
├── cc-offline-kit-linux-x86_64-v1.0.0.tar.gz.sha256
└── cc-offline-kit-linux-x86_64-v1.0.0.manifest.json
```

------------------------------------------------------------------------

## 6. 详细开发任务

## P0：协议兼容性 PoC

**目标：** 在打包系统开发之前，证明 Claude Code 能通过适配器调用真实内网
OpenAI Chat Completions API，并完成 Agent 工具调用。

### Feature P0-01：获取真实 API 参数

输入：

-   内网 API Base URL。
-   API Key。
-   模型名称。
-   上游 API 规范或服务端说明。
-   模型上下文长度、工具调用支持情况（若可获得）。

任务：

1.  确认接口是标准 Chat Completions，还是仅"兼容 OpenAI"但存在定制。
2.  确认认证方式。
3.  确认模型 ID。
4.  确认是否支持流式响应。
5.  确认是否支持原生 Tool Calling。
6.  确认最大上下文及最大输出 Token。
7.  确认限流和超时策略。

验收：

-   形成 `docs/API-COMPATIBILITY.md`。
-   记录接口差异和未知项。
-   不将未经验证的能力标记为支持。

### Feature P0-02：适配器 PoC

任务：

1.  在外网或可访问内网 API 的测试环境安装候选 LiteLLM 版本。
2.  配置 OpenAI-compatible 上游。
3.  暴露 Claude Code 可使用的 Anthropic Messages API。
4.  使用 Claude Code 配置本地适配器地址。
5.  验证普通消息和流式输出。
6.  验证工具调用及工具结果回传。

验收：

-   普通对话成功。
-   Streaming 成功。
-   至少完成一次工具调用闭环。
-   错误响应不会被错误地转换成成功响应。
-   记录适配器版本和配置。

### Feature P0-03：Agent 端到端 PoC

准备一个小型测试仓库，植入可稳定复现的代码缺陷。

任务：

1.  让 Claude Code 读取文件。
2.  让它定位指定缺陷。
3.  让它修改代码。
4.  让它执行测试命令。
5.  让它根据测试结果继续修复。
6.  检查最终 diff 和测试结果。

验收：

-   不是只返回一段文本，而是真实完成文件和命令工具调用。
-   最终代码变更符合任务要求。
-   测试结果可复现。
-   失败原因可归类。

**P0 通过后才进入 P1。** 如果关键 Tool Calling
不可用，应暂停打包工作，先解决模型或适配器兼容性。

------------------------------------------------------------------------

## P1：外网 Builder

### Feature P1-01：构建环境检查

任务：

-   检查 Ubuntu 版本。
-   检查 `x86_64` 架构。
-   检查 glibc。
-   检查磁盘空间。
-   检查下载工具和构建工具。
-   输出结构化环境报告。

验收：

-   不满足条件时明确失败。
-   不在构建过程中静默使用未知版本依赖。

### Feature P1-02：Claude Code 发行产物获取

任务：

1.  研究官方 Native Installer 的发行和更新机制。
2.  确定可合法再分发或可内部封装的官方发行产物。
3.  支持固定版本下载。
4.  记录下载来源和版本。
5.  校验官方提供的哈希或签名（若官方提供）。
6.  检查 ELF 架构、动态库和运行条件。
7.  验证离线启动。

注意：

-   不要假设在线安装器缓存就是完整的可分发运行目录。
-   不要绕过官方校验。
-   不修改 Claude Code 二进制。
-   发布前确认官方许可及再分发条款；如不允许再分发，应改为提供合规的获取流程，而不是把官方二进制放入包中。

验收：

-   能固定版本获取产物。
-   校验失败时构建终止。
-   在目标 Ubuntu 环境中可执行。
-   记录最低系统要求。

### Feature P1-03：适配器运行时离线准备

优先验证 Python venv + wheelhouse 方案。

任务：

1.  固定 Python 版本。
2.  固定 LiteLLM 版本。
3.  下载所有 Python wheel 依赖。
4.  检查是否存在仅提供源码包的依赖。
5.  检查原生扩展及系统动态库依赖。
6.  将 Python 解释器纳入包，或明确目标系统必须预装的 Python 条件。
7.  在干净环境中离线重建运行环境。
8.  启动适配器并执行健康检查。

关键约束：

-   不直接复制外网机器的 venv 并假定它可在内网使用。
-   不允许安装时访问 PyPI。
-   不允许缺失依赖时自动联网补装。
-   对系统动态库依赖建立清单。

验收：

-   无网络环境下能创建或启用适配器运行环境。
-   适配器可以启动。
-   依赖版本全部可追溯。

### Feature P1-04：配置模板与发布清单

任务：

-   生成配置模板。
-   生成 `manifest.json`。
-   生成 `SHA256SUMS`。
-   记录所有组件版本。
-   记录文件大小和校验值。
-   记录构建时间、构建主机信息和来源。

验收：

-   包内文件均有校验记录。
-   manifest 与实际内容一致。
-   不包含真实 API Key。

### Feature P1-05：构建与打包入口

提供：

``` bash
make check
make fetch
make build
make test
make package
make clean
```

验收：

-   `make build` 可重复执行。
-   失败时返回非零状态码。
-   构建产物不覆盖已有发布包，除非显式指定。
-   最终生成 tar.gz、SHA256 和 manifest。

------------------------------------------------------------------------

## P2：内网 Installer

### Feature P2-01：安装前检查

执行：

``` bash
./install.sh
```

检查：

-   操作系统及版本。
-   CPU 架构。
-   glibc 版本。
-   磁盘空间。
-   安装目录权限。
-   目标文件是否存在。
-   包完整性。
-   必要系统命令是否存在。

支持：

-   用户目录安装：`~/.local/opt/cc-offline-kit/`
-   管理员安装：`/opt/cc-offline-kit/`

个人安装不要求 root。管理员安装需要明确提示权限要求。

### Feature P2-02：安装布局和版本管理

建议用户数据目录：

``` text
~/.config/cc-offline-kit/
├── config.env
├── adapter.yaml
└── settings.json
```

用户状态目录：

``` text
~/.local/state/cc-offline-kit/
├── adapter.pid
├── logs/
└── backups/
```

程序目录：

``` text
~/.local/opt/cc-offline-kit/
├── releases/
│   ├── 1.0.0/
│   └── 1.1.0/
└── current -> releases/1.0.0
```

验收：

-   程序和用户配置分离。
-   升级不覆盖配置。
-   能识别当前版本。
-   多用户配置相互隔离。

### Feature P2-03：交互式配置

执行：

``` bash
./configure.sh
```

需要配置：

-   上游 API Base URL。
-   上游 API Key。
-   上游模型名称。
-   本地适配器监听地址。
-   本地适配器端口。
-   本地适配器认证 Key。
-   可选超时和并发参数。

要求：

-   Key 隐藏输入。
-   输入校验。
-   支持重新配置。
-   支持非交互式参数或环境变量输入。
-   配置文件权限为 `600`。
-   不在日志、错误输出和诊断报告中打印 Key。
-   不把 Key 放进进程命令行参数。

非交互式配置示例：

``` bash
./configure.sh \
  --api-base "http://internal-api.example/v1" \
  --model "internal-coding-model"
```

Key 应通过安全的交互输入或受控的 secret 文件传入，不建议通过 shell
命令行明文传递。

### Feature P2-04：Adapter 生命周期管理

提供：

``` bash
./start.sh
./stop.sh
./restart.sh
./status.sh
```

启动流程：

1.  检查配置文件。
2.  检查端口是否被占用。
3.  检查适配器运行环境。
4.  启动适配器。
5.  等待健康检查成功。
6.  返回运行状态。

停止流程：

1.  检查 PID 文件。
2.  校验进程确实属于本工具。
3.  发送正常终止信号。
4.  超时后按策略处理。
5.  清理过期 PID 文件。

安全要求：

-   默认只监听 `127.0.0.1`。
-   PID 文件不能作为唯一的进程身份依据。
-   日志必须脱敏。
-   不允许普通用户停止其他用户的实例。

第一版使用用户级进程管理即可；后续再增加 user-level systemd 集成。

### Feature P2-05：Claude Code 启动器

提供：

``` bash
cc
cc --version
cc doctor
cc -p "分析当前目录代码"
```

启动器职责：

1.  读取用户配置。
2.  检查必要环境变量。
3.  检查或启动本地适配器。
4.  执行本地健康检查。
5.  设置 Claude Code 所需的 Anthropic 兼容端点和认证配置。
6.  将其余参数原样传递给 Claude Code。
7.  退出时按策略保留或关闭适配器。

必须验证参数透传、信号处理、退出码和交互式终端行为。

### Feature P2-06：诊断工具

执行：

``` bash
cc doctor
```

检查：

-   OS 和 CPU 架构。
-   Claude Code 版本。
-   适配器版本。
-   配置文件是否存在。
-   配置字段是否合法。
-   本地端口是否可用。
-   适配器是否运行。
-   内网 API 是否可达。
-   认证是否有效。
-   模型是否可用。

输出必须脱敏。诊断报告可以导出，但不能包含 API Key、Authorization Header
或敏感请求体。

------------------------------------------------------------------------

## P3：自动化测试

### Feature P3-01：离线安装测试

测试场景：

-   干净 Ubuntu 安装。
-   禁止公网访问后安装。
-   非 root 用户安装。
-   管理员安装。
-   重复安装。
-   配置文件已存在。
-   压缩包损坏。
-   SHA256 不匹配。
-   错误 CPU 架构。
-   不满足最低 glibc 版本。
-   磁盘空间不足。

验收：所有失败场景都有明确错误，不留下不可恢复的半安装状态。

### Feature P3-02：API 兼容性测试

测试：

-   普通对话。
-   多轮对话。
-   Streaming。
-   Tool Calling。
-   多次工具调用。
-   工具结果回传。
-   长上下文。
-   上下文超限。
-   401 / 403。
-   429。
-   5xx。
-   上游超时。
-   网络中断。
-   图片输入（若纳入支持范围）。

验收：每项能力都有测试结果和支持状态，不把未验证能力标为通过。

### Feature P3-03：真实 Agent 工作流测试

测试仓库：

``` text
agent-test-project/
├── src/
│   ├── main.c
│   ├── parser.c
│   └── parser.h
├── tests/
│   └── test_parser.c
└── README.md
```

任务：

1.  读取项目。
2.  定位预置 Bug。
3.  修改代码。
4.  执行测试。
5.  根据失败结果继续修复。
6.  输出变更摘要。

验收：

-   确实发生工具调用。
-   文件变更符合任务要求。
-   测试命令真实执行。
-   最终测试通过。
-   diff 可审查。
-   测试过程可重复。

### Feature P3-04：稳定性测试

-   连续运行 1 小时。
-   多轮长对话。
-   多次工具调用。
-   大量文件读取。
-   上下文压缩场景。
-   适配器异常退出。
-   适配器重启。
-   上游网络短暂中断。
-   多用户并发（团队模式适用）。

记录成功率、错误率、响应时间和失败原因。

### Feature P3-05：安全测试

-   Key 不出现在日志。
-   Key 不出现在命令行参数。
-   配置权限正确。
-   普通用户不能读取其他用户配置。
-   适配器默认不监听公网。
-   不发生意外外网请求。
-   包篡改可被校验发现。
-   日志和诊断文件自动脱敏。

------------------------------------------------------------------------

## P4：升级、回滚和卸载

### Feature P4-01：升级

``` bash
./upgrade.sh new-package.tar.gz
```

流程：

1.  校验新包。
2.  检查目标平台。
3.  备份当前版本和必要状态。
4.  解压到新的版本目录。
5.  执行安装后检查。
6.  切换 `current`。
7.  执行健康检查。
8.  成功则保留旧版本一段时间。
9.  失败则恢复旧版本。

验收：

-   升级成功后配置保留。
-   升级失败可自动回滚。
-   不覆盖用户工作目录。
-   不删除用户数据。

### Feature P4-02：卸载

``` bash
./uninstall.sh
```

提供：

1.  只删除程序。
2.  删除程序和用户配置。
3.  保留或删除日志、备份。

默认只删除程序，删除配置必须二次确认。

------------------------------------------------------------------------

## P5：团队分发模式

第一版通过同一离线包支持多台机器独立安装。

### 模式 A：每台机器本地 Adapter

``` text
PC-01: Claude Code -> Local Adapter ─┐
PC-02: Claude Code -> Local Adapter ─┼-> 内网 OpenAI API
PC-03: Claude Code -> Local Adapter ─┘
```

特点：

-   无需额外部署中央服务。
-   每台机器独立配置 API Key。
-   故障隔离较好。
-   适合第一版。

### 模式 B：中央团队 Gateway

``` text
PC-01: Claude Code ─┐
PC-02: Claude Code ─┼-> Team Gateway -> 内网 OpenAI API
PC-03: Claude Code ─┘
```

特点：

-   集中管理模型映射。
-   集中管理访问策略和日志。
-   需要服务器运维、认证、访问控制和容量规划。
-   Gateway 不应暴露给不可信网络。

模式 B 属于后续扩展，不阻塞 v1.0。

------------------------------------------------------------------------

## 7. 里程碑计划

  里程碑   主要工作             交付物                         退出条件
  -------- -------------------- ------------------------------ ------------------------
  M0       API 和模型能力摸底   API 兼容性报告                 关键能力已确认
  M1       LiteLLM PoC          PoC 配置和测试记录             Agent 工具调用闭环成功
  M2       Builder              外网构建脚本                   可生成校验完整的离线包
  M3       Installer            安装、配置、启动、诊断脚本     干净内网环境安装成功
  M4       自动化测试           API / Agent / Offline 测试集   核心测试通过
  M5       生命周期管理         升级、回滚、卸载               升级失败可恢复
  M6       v1.0 发布            Release 包和文档               发布验收全部通过

开发顺序必须遵循 M0 → M1 → M2 → M3 → M4 → M5 → M6。M1
未通过时，不应投入大规模打包开发。

------------------------------------------------------------------------

## 8. v1.0 验收标准

### 构建

-   [ ] 外网 Ubuntu 可一键构建。
-   [ ] Claude Code 版本固定且来源可追溯。
-   [ ] 适配器和依赖版本固定。
-   [ ] 生成 manifest 和 SHA256。
-   [ ] 不包含真实 API Key。
-   [ ] 构建失败返回非零状态码。

### 离线安装

-   [ ] Ubuntu x86_64 安装成功。
-   [ ] 无公网条件下完成安装。
-   [ ] 不执行 npm 在线安装。
-   [ ] 不访问 PyPI。
-   [ ] 不要求内网 apt 在线安装依赖。
-   [ ] 支持个人用户安装。
-   [ ] 支持管理员部署到多台机器。

### 配置和启动

-   [ ] 支持 API URL、Key、模型名称配置。
-   [ ] 支持交互式配置。
-   [ ] 支持自动化配置。
-   [ ] Key 权限和日志脱敏符合要求。
-   [ ] `cc` 可以启动 Claude Code。
-   [ ] 原始 CLI 参数和退出码正确透传。

### Agent 能力

-   [ ] 普通对话成功。
-   [ ] Streaming 成功。
-   [ ] Tool Calling 成功。
-   [ ] 多轮工具调用成功。
-   [ ] 能完成真实代码修改和测试任务。
-   [ ] 不支持的功能有明确说明。

### 生命周期和安全

-   [ ] 支持状态查看和诊断。
-   [ ] 支持升级。
-   [ ] 支持失败回滚。
-   [ ] 支持卸载。
-   [ ] 不泄漏 API Key。
-   [ ] 默认不对外暴露本地 Adapter。
-   [ ] 安装包篡改能够被发现。

------------------------------------------------------------------------

## 9. 关键技术决策记录

  决策项         v1.0 决策                 原因
  -------------- ------------------------- ----------------------------
  目标架构       Ubuntu x86_64             明确首版范围
  Claude Code    官方 Linux 原生发行产物   减少 Node/npm 运行时依赖
  上游协议       OpenAI Chat Completions   与内网现有服务匹配
  协议适配       优先评估 LiteLLM          避免第一版自研完整协议转换
  运行时         固定 Python + 离线依赖    降低内网安装复杂度
  安装方式       用户目录优先              不要求普通用户 root 权限
  Adapter 监听   默认 127.0.0.1            降低暴露面
  团队模式       首版每机本地 Adapter      降低部署复杂度
  配置管理       程序与用户配置分离        支持升级和回滚
  发布校验       manifest + SHA256         确保文件完整性

------------------------------------------------------------------------

## 10. 开发执行规范

### 10.1 开发方式

-   先完成 P0 PoC，再进入打包。
-   一个 Feature 一个独立任务。
-   每个 Feature 必须包含实现、测试和文档更新。
-   不允许只写脚本而不提供验证。
-   不允许以模拟 API 返回代替真实内网模型验证。
-   不允许在缺少证据时宣称完全兼容 Claude Code。

### 10.2 每个 Feature 的交付要求

每项任务至少交付：

1.  实现代码。
2.  自动化测试。
3.  测试运行记录。
4.  设计或使用文档。
5.  已知限制。
6.  验收结果。

### 10.3 推荐执行顺序

``` text
需求与 API 摸底
      |
      v
LiteLLM 协议 PoC
      |
      v
真实 Agent 工作流验证
      |
      v
Claude Code 离线产物封装
      |
      v
Python / Adapter 离线 Runtime
      |
      v
Installer 和配置管理
      |
      v
离线环境端到端测试
      |
      v
升级 / 回滚 / 卸载
      |
      v
v1.0 发布
```

------------------------------------------------------------------------

## 11. 官方文档与参考项目

### Claude Code

-   安装：<https://code.claude.com/docs/en/setup>
-   第三方集成：<https://code.claude.com/docs/en/third-party-integrations>
-   环境变量：<https://code.claude.com/docs/en/settings>

### LiteLLM

-   GitHub：<https://github.com/BerriAI/litellm>
-   Claude Code
    集成：<https://docs.litellm.ai/docs/proxy/client_setup/claude_code>
-   支持端点：<https://docs.litellm.ai/docs/supported_endpoints>
-   配置文档：<https://docs.litellm.ai/docs/proxy/configs>

### 实施前需要核对的事项

-   Claude Code 官方发行产物的获取、校验和再分发许可。
-   目标 Claude Code 版本的环境变量和第三方 API 配置要求。
-   LiteLLM 对 Anthropic Messages API 的实际支持范围。
-   内网模型对 Tool Calling、Streaming 和长上下文的实际支持。
-   内网 Ubuntu 的最低版本、glibc 和系统库情况。

------------------------------------------------------------------------

## 12. 第一周建议执行任务

第一周不要急于完成完整安装器，先把最大风险消除。

  顺序   任务                                    结果
  ------ --------------------------------------- ------------------
  1      获取内网 API 文档和真实调用参数         API 信息表
  2      测试 OpenAI Chat Completions 普通请求   基础连通性记录
  3      测试流式响应                            SSE 测试记录
  4      测试原生 Tool Calling                   工具调用记录
  5      部署 LiteLLM 并配置上游                 Adapter PoC
  6      配置 Claude Code 使用本地 Adapter       Claude Code 连通
  7      完成代码修改、测试的 Agent 闭环         P0 验收报告

第一周最终必须回答：

**内网模型 + LiteLLM 是否足以支撑 Claude Code 完成真实开发任务？**

只有得到肯定且有测试证据的答案，才正式进入离线安装包工程。

------------------------------------------------------------------------

## 13. 最终交付物清单

``` text
cc-offline-kit/
├── 源码仓库
├── 外网 Builder
├── 内网 Installer
├── 协议适配器配置
├── 自动化测试集
├── API 兼容性报告
├── 构建与安装文档
├── 安全说明
├── 故障排查文档
└── Release
    ├── cc-offline-kit-linux-x86_64-v1.0.0.tar.gz
    ├── cc-offline-kit-linux-x86_64-v1.0.0.tar.gz.sha256
    └── cc-offline-kit-linux-x86_64-v1.0.0.manifest.json
```

**项目成功的最终定义：** 在一台没有公网访问能力的干净 Ubuntu x86_64
机器上，用户使用离线包完成安装，配置内网 OpenAI Chat Completions API 的
URL、Key 和模型名称，启动 Claude
Code，并通过真实工具调用完成代码读取、修改和测试；整个过程不需要在线安装依赖，也不需要人工修补安装环境。

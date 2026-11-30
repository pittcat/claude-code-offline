# API 兼容性记录

本文只记录已用真实服务验证的事实。未知能力不得写成“支持”。

## 验证环境

- 日期：2026-11-30
- 上游：`http://172.16.10.94:3000/v1`
- 本机 adapter：LiteLLM `1.110.2`，Anthropic `/v1/messages`
- Claude Code：`2.1.310`
- 证据文件：原始探测曾保存于 `/tmp/cc-p0-probe.json` 与 `/tmp/cc-litellm-anthropic-probe.json`（本仓库不包含 API Key）

## 上游模型清单

上游 `/models` 返回：

- `hs-dsv4-pro`
- `hs-glm5.3-flash`
- `hs-dsv4.1-flash`
- `hs-glm5.2`

错误 key 返回 401，错误消息表明上游自身也类似 LiteLLM 网关：`LiteLLM Virtual Key expected`。错误模型返回 403，并列出当前 team 可访问模型。

## Chat Completions 直测结论

| 模型 | 普通响应 | streaming | tool calling | 备注 |
|---|---|---|---|---|
| `hs-dsv4-pro` | 200，精确 `PONG`，`stop` | 200，17 events，`1 2 3`，`stop` | 完整两轮闭环成功 | 当前首选默认模型 |
| `hs-glm5.2` | 200，但曾输出 `PONG</think>PONG` | 200，低 max_tokens 探测中 `length` | 闭环成功 | thinking 泄漏/截断怪癖，不作默认 |
| `hs-dsv4.1-flash` | 200，`PONG` | 200，但低 max_tokens 探测中内容为空且 `length` | 闭环成功 | 低输出预算下 reasoning 可能耗尽 token |
| `hs-glm5.3-flash` | 200，`PONG` 但 `length` | 200，`1 2 3` 但 `length` | 闭环成功 | finish reason 怪癖，不作默认 |

`hs-dsv4-pro` 工具调用证据：第一轮 `finish_reason=tool_calls`，调用 `get_current_weather({"city":"Shanghai"})`；tool result 回传后第二轮 200/`stop`，正确总结天气。

## LiteLLM Anthropic Messages 适配结论

配置关键项：

```yaml
use_chat_completions_url_for_anthropic_messages: true
```

已验证：

- streaming text：HTTP 200，26 个 Anthropic 风格事件，最终文本 `1 2 3`，`stop_reason=end_turn`。
- 非流式 tool calling：HTTP 200，`stop_reason=tool_use`，一个 `tool_use` block，参数 JSON 完整。
- tool result 回传：第二轮 HTTP 200，`stop_reason=end_turn`，正确使用工具结果回答。
- streaming tool calling：HTTP 200，18 个事件，工具参数增量拼接后 JSON 完整。

观察到的语义差异：

- LiteLLM 响应中出现 `thinking` content block，但 `signature: null`；不能声称支持 Anthropic 原生 thinking 签名/回放语义。
- 本地 adapter 使用错误 key 时，在 PoC 配置下返回 400，错误为 LiteLLM `no_db_connection`/`No connected db`，不是理想 401/403。必须作为适配层已知缺陷记录。
- usage 字段存在，但上游/适配器 token 计数口径与 Claude 原生口径未验证一致。

## Claude Code 真实 Agent 闭环

已验证 Claude Code `2.1.310` 通过本 adapter 完成真实 coding agent 工作流：

1. 复制一个含故意 bug 的 C fixture；bug 是 `src/parser.c` 中 `sum = value;` 应为 `sum += value;`。
2. Claude Code 调用 Bash/Read/Edit/Bash，读取 README、源码和测试，编辑一行并运行 `./run_tests.sh`。
3. 最终结果 `all parser tests passed`。
4. 运行约 18.5 秒，12 turns，无 permission denials。

这不是文本层伪验证，而是文件读取、编辑和测试闭环证据。可重复测试入口：`tests/test-agent-workflow.sh`。

## 错误与超时行为

2026-11-30 对真实上游补充验证：

- 错误上游 key：HTTP 401，`Authentication Error, Invalid proxy server token passed`。
- 错误模型：HTTP 403，错误消息列出当前 team 可访问模型。
- 慢上游超时：adapter 配置 `UPSTREAM_TIMEOUT_SECONDS=2` 后，慢 fake upstream 触发 LiteLLM `APITimeoutError`，Anthropic Messages 端点返回 HTTP 408，错误消息包含 `Request timed out` 与 timeout 值。LiteLLM 可能按内部策略重试，端到端耗时可高于单次 timeout；不能把 timeout 当作硬性总时延保证。
- 本地 adapter 错误 key 仍可能返回 LiteLLM `no_db_connection`/HTTP 400，而不是理想 401/403；这是已知适配层缺陷，不影响正确 key 的正常链路。
- 429、5xx、断流重连、并发限流仍未做完整矩阵验证。

## 明确未验证/不支持声明

以下能力尚未验证，不得对外声称支持：

- 上下文长度与超限错误语义
- 最大输出 token 边界
- 429、5xx 到 Anthropic error 的完整映射
- 图片/多模态输入
- prompt caching
- thinking 的完整签名、加密、回放和预算语义
- 速率限制与并发行为
- Claude Code 全部 telemetry/registry 外联及其禁用方式
- 非 `hs-dsv4-pro` 模型作为生产默认模型的稳定性

## 代理环境注意

本机曾出现 adapter `/v1/messages` 初次连接 `RemoteDisconnected`，随后通过显式 `NO_PROXY` 和健康等待后成功。工程复测确认两类独立问题：直连本机时必须显式处理 localhost no_proxy；同时若 Claude Code 继承用户目录中大量 MCP/plugin/customization，可能出现启动慢或请求未到达 adapter。产品 launcher 因此默认使用 `CLAUDE_CONFIG_DIR=$CC_OFFLINE_CONFIG_HOME` 做受控隔离，并设置 `DISABLE_TELEMETRY=1`、`DISABLE_ERROR_REPORTING=1`、`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`。adapter 保留部署环境的代理策略访问显式配置的上游，并启用 LiteLLM offline mode 阻止 LiteLLM 后台目录/release 外联；该边界由 `tests/test-adapter-offline-env.sh` 验证。

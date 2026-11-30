# 故障处理

## adapter 启动失败

1. `./status.sh` 看 pid/health。
2. `tail -n 100 ~/.local/state/cc-offline-kit/logs/adapter.log`。
3. 若日志含 secret，不要直接外发；使用 `scripts/redact-secrets.sh`。
4. 常见原因：端口占用、`config.env` 缺变量、wheelhouse 缺失、上游不可达。

## 端口占用

`start.sh` 会拒绝使用已占用端口。修改：

```bash
./configure.sh --adapter-port 4100
./restart.sh
```

## 401 / 403

- 上游错误 key 通常表现为 401；目标网关曾返回 `LiteLLM Virtual Key expected`。
- 错误模型可能返回 403，并列出了 team 可用模型。
- 注意：P0 中本地 adapter 错误 key 曾返回 LiteLLM `400 no_db_connection`，不是理想 401/403；这是已知适配层行为差异，不能据此误判上游 key 无效。

## Claude Code 报 unrecognized model

P0 中 alias `claude-code` 曾出现无害 warning：`[claude-code:unrecognized_model]`。只要能完成 `/v1/messages` 请求和工具闭环，该 warning 不阻断；正式发布可用更像 Claude 命名的小心实验，但未验证前不得声称消除。

## streaming 中断或 RemoteDisconnected

先确认 shell 代理变量。本地 adapter 访问必须包含：

```bash
NO_PROXY=127.0.0.1,localhost
no_proxy=127.0.0.1,localhost
```

`cc` 和 adapter launch 已显式设置。若仍失败，看 adapter log 中上游连接错误。

## doctor 失败

运行：

```bash
cc doctor
```

它检查平台、基础命令、Claude binary、配置权限、adapter 健康、上游 `/models` 鉴权和模型存在性。doctor 不打印 key。

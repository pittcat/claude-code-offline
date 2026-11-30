# 安全说明

## 密钥处理

- 仓库和发布包不得包含真实上游 API Key。
- `configure.sh` 只把上游 key 写入用户 `config.env`，权限 600。
- `adapter.yaml` 使用 `os.environ/UPSTREAM_API_KEY`，不写明文 key。
- 启动器通过环境变量传 `LOCAL_ADAPTER_KEY` 给 Claude Code；不得把 key 放入命令行参数。
- 终端诊断输出先经过 `redact-secrets.sh`；但如果把完整 adapter debug log 发给他人，仍须人工复查。

## 网络边界

- Adapter 默认监听 `127.0.0.1`。
- `0.0.0.0` 被默认拒绝，只有显式 `--allow-remote-adapter` 才允许；这不是推荐配置。
- Claude Code 到本机 adapter 设置 `NO_PROXY/no_proxy`，避免本地流量被代理环境劫持。
- adapter 保留部署环境的代理变量访问用户显式配置的上游；启用 `LITELLM_OFFLINE_MODE`、本地 model cost map/blog/release check，避免 LiteLLM 自身后台目录外联。
- 安装、启动、诊断和升级不访问公网、npm、PyPI 或 apt。唯一模型 API 访问是用户配置的上游；其连通性遵循目标机器代理/DNS/防火墙策略。

## Claude Code 外联审计

P0 debug 日志显示 Claude Code 会尝试 Anthropic telemetry/metrics/registry 相关连接。launcher 和 settings 模板现在显式设置 `DISABLE_TELEMETRY=1`、`DISABLE_ERROR_REPORTING=1`、`CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1`；这降低但不能替代目标内网抓包/代理审计。发布前仍应按组织政策通过 DNS/代理/防火墙阻断并验证无残余外联。

## 二进制完整性

- Claude Code 二进制未经修改，checksum/size 来自官方 manifest。
- Python runtime 和全部 wheel 均有 SHA256 记录。
- 包内 `SHA256SUMS` 在安装时校验；tar.gz 另有 sidecar checksum。

## 合规约束

官方 `Legal and compliance` 文档说明：除非另有约定，在产品或服务中预装/运行 Claude Code 需同意 Commercial Terms of Service，并满足至少两项条件：二进制不得修改；不得移除、禁用或限制其内置认证方式；不得代用户转售或中介 Claude 使用，终端用户需使用自己的 Anthropic 或受支持第三方推理提供方凭据并自行承担计费。

本项目构建器不修改二进制，也不移除认证机制。即便如此，组织在对外产品化、公开发布或跨主体分发前仍应由法务确认适用条款；内部团队分发也应确认每个使用者的推理凭据和计费关系符合上述条件。若法务不允许打包分发，应改为用户在外网自行下载官方二进制并交给 builder 校验/封包的流程。

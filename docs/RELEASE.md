# 发布验收清单

## 构建验收

- [ ] `make check` 通过。
- [ ] `make build` 通过，dist 三件产物存在。
- [ ] `SHA256SUMS` 在安装包内校验通过。
- [ ] `manifest.json` 文件数量与 staging 实际文件一致。
- [ ] 文本扫描无真实 `sk-*` secret。

## 安装验收

- [ ] 在无公网或断网命名空间/虚拟机中解压安装成功。
- [ ] `./install.sh --user` 可重复执行且不覆盖配置。
- [ ] `config.env` 权限为 600，目录权限合理。
- [ ] `./configure.sh --non-interactive` 成功；`adapter.yaml` 无明文 key。
- [ ] `./start.sh`、`./status.sh`、`./stop.sh` 状态一致。

## API 验收

- [ ] `tests/test-api-basic.sh` 通过。
- [ ] `tests/test-streaming.sh` 通过。
- [ ] `tests/test-tool-calling.sh` 通过。
- [ ] `tests/test-agent-workflow.sh` 通过，且 stream-json 中观察到 Bash/Edit 工具调用，最终测试真实变绿。

## 安全与合规验收

- [ ] 对内网目标环境完成 Claude Code 外联审计并记录处置。
- [ ] 确认 Claude Code 二进制再分发许可。
- [ ] 错误 key、错误模型、429/5xx/超时行为已写入 `docs/API-COMPATIBILITY.md`。
- [ ] 发布说明明确未验证能力，不夸大兼容性。

## 当前状态

P0 已证明核心链路可行，但发布清单仍应按目标网络重新执行。无 Docker 环境下，“干净离线机器”可用未配置公网的 Ubuntu VM、网络命名空间或独立物理机替代，测试方案必须预先记录。

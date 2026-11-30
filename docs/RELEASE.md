# 发布验收清单

## 构建验收

- [x] `make check` / `builder/check-build-host.sh` 通过。
- [x] `builder/package.sh --force` 通过，dist 三件产物存在。
- [x] 包内 `SHA256SUMS` 在安装/升级路径中校验通过。
- [x] tar.gz sidecar `sha256sum --check` 通过。
- [x] `manifest.json` 随最终 stage 生成。
- [x] 文本扫描无真实 `sk-*` secret。

## 安装验收

- [x] poisoned proxy/package index 环境下安装、adapter venv 创建、启动、健康检查、停止通过。
- [ ] 在真正无公网的 Ubuntu VM/物理机上复核（本机无 Docker/user namespace，已用代理投毒测试替代但不等价）。
- [x] `./install.sh --user` 可重复执行且不覆盖配置。
- [x] 篡改、磁盘不足、launcher 冲突失败场景不产生半安装状态。
- [x] `config.env` 权限为 600，`adapter.yaml` 无明文 key。
- [x] `./configure.sh --non-interactive` 成功。
- [x] `./start.sh`、`./status.sh`、`./stop.sh` 状态一致。
- [ ] root/admin 安装与多用户隔离真机验收。

## API 验收

- [x] `tests/test-api-basic.sh` 通过。
- [x] `tests/test-streaming.sh` 通过。
- [x] `tests/test-tool-calling.sh` 通过。
- [x] `tests/test-api-errors.sh`：401/403 错误映射通过。
- [x] `tests/test-api-error-matrix.sh`：429/5xx/上下文超限/400 错误映射通过。
- [x] `tests/test-timeout-mapping.sh`：上游超时映射为 408/timeout 错误。
- [x] `tests/test-agent-workflow.sh` 通过，观察到工具调用，最终测试真实变绿。
- [ ] 长上下文、断流重试、并发矩阵。

## 生命周期和安全验收

- [x] `cc doctor` 通过。
- [x] `tests/test-upgrade-lifecycle.sh`：sidecar 校验失败、升级成功、失败回滚、卸载确认通过。
- [x] bundled tools：`tests/test-bundled-tools.sh`、`tests/test-claude-config-loading.sh`、`tests/test-cc-mock-session.sh` 通过。
- [x] `tests/test-adapter-offline-env.sh`：LiteLLM offline guards 生效，无远程 catalog/release fetch。
- [x] adapter 默认监听 `127.0.0.1`；`0.0.0.0` 需显式 `--allow-remote-adapter`。
- [x] key 不出现在 adapter.yaml、命令行参数或诊断输出（静态检查 + `/proc` cmdline 抽查）。
- [ ] 目标内网抓包/代理审计。
- [ ] 法务确认 Claude Code 二进制再分发许可。

## 稳定性验收

- [x] 10 分钟 adapter health + inference smoke 通过（10 iterations，0 failures）。
- [ ] 1 小时 soak、多轮长对话、大文件读取、上下文压缩、多用户并发。

## 当前状态

工程实现与本机可验证项已完成。发布放行仍取决于：目标无公网环境复核、目标内网外联审计、法务许可确认、以及按团队规模决定是否执行 1 小时 soak。

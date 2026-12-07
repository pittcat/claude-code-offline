# 项目组件清单

当前 kit 版本为 `1.6.0`。通过本项目打包流程添加的扩展 skill 和 CLI 共 **49 项**（46 个 skill + 3 个 CLI）。Claude Code、适配器及基础运行时的版本见 `builder/pins.env`；构建事实以包内 `vendor/bundled-tools/component-manifest.json` 为准。本清单已按 v1.6.0 最终包和 `docs/VERIFICATION-RESULTS.md` 的验证记录同步。

## Skill 包分组

| Skill 包 | 版本或 commit | skill 数 | 来源 |
| --- | --- | ---: | --- |
| compound-engineering | `3.39.0` / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | 38 | https://github.com/EveryInc/compound-engineering-plugin |
| effective-html | `0.0.0-git.5ce160a` / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | 8 | https://github.com/plannotator/effective-html |

## 组件明细

| 类型 | 名称 | 上游版本或 commit | 来源 | 安装入口 |
| --- | --- | --- | --- | --- |
| CLI | `ripgrep` | 16.0.0 | https://github.com/BurntSushi/ripgrep | `cc-kit-rg`；`cc` 会话内优先使用随包 `rg`；无冲突时也提供 `rg` 链接 |
| CLI | `zvec-grep`（含首次运行嵌入模型 `minishlab/potion-code-16M-v2` revision `e9d2a44ca6a05ac6685f3b23709ea57eb7352d5b`） | 0.3.1 | https://github.com/zvec-ai/zvec-grep | `cc-kit-zg`；`cc` 会话内优先使用随包 `zg`；无冲突时也提供 `zg` 链接 |
| CLI | `ssh-mcp` | 0.2.0 / commit `37381ddc68a941b62ed8557dcbb5644dc3b6c5fd` | https://github.com/slepp/ssh-mcp | `cc-kit-ssh-mcp`；注册为 MCP 服务器（`claude mcp add ssh-mcp -- cc-kit-ssh-mcp`）；无冲突时也提供 `ssh-mcp` 链接 |
| skill | `ce-babysit-pr` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-babysit-pr/`；调用 `/ce-babysit-pr` |
| skill | `ce-bakeoff` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-bakeoff/`；调用 `/ce-bakeoff` |
| skill | `ce-brainstorm` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-brainstorm/`；调用 `/ce-brainstorm` |
| skill | `ce-code-review` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-code-review/`；调用 `/ce-code-review` |
| skill | `ce-commit` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-commit/`；调用 `/ce-commit` |
| skill | `ce-commit-push-pr` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-commit-push-pr/`；调用 `/ce-commit-push-pr` |
| skill | `ce-compound` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-compound/`；调用 `/ce-compound` |
| skill | `ce-compound-refresh` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-compound-refresh/`；调用 `/ce-compound-refresh` |
| skill | `ce-debug` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-debug/`；调用 `/ce-debug` |
| skill | `ce-doc-review` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-doc-review/`；调用 `/ce-doc-review` |
| skill | `ce-dogfood` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-dogfood/`；调用 `/ce-dogfood` |
| skill | `ce-explain` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-explain/`；调用 `/ce-explain` |
| skill | `ce-handoff` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-handoff/`；调用 `/ce-handoff` |
| skill | `ce-help` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-help/`；调用 `/ce-help` |
| skill | `ce-ideate` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-ideate/`；调用 `/ce-ideate` |
| skill | `ce-noslop` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-noslop/`；调用 `/ce-noslop` |
| skill | `ce-optimize` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-optimize/`；调用 `/ce-optimize` |
| skill | `ce-plan` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-plan/`；调用 `/ce-plan` |
| skill | `ce-polish` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-polish/`；调用 `/ce-polish` |
| skill | `ce-pov` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-pov/`；调用 `/ce-pov` |
| skill | `ce-product-pulse` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-product-pulse/`；调用 `/ce-product-pulse` |
| skill | `ce-promote` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-promote/`；调用 `/ce-promote` |
| skill | `ce-proof` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-proof/`；调用 `/ce-proof` |
| skill | `ce-prototype` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-prototype/`；调用 `/ce-prototype` |
| skill | `ce-resolve-pr-feedback` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-resolve-pr-feedback/`；调用 `/ce-resolve-pr-feedback` |
| skill | `ce-retro` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-retro/`；调用 `/ce-retro` |
| skill | `ce-retune` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-retune/`；调用 `/ce-retune` |
| skill | `ce-riffrec-feedback-analysis` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-riffrec-feedback-analysis/`；调用 `/ce-riffrec-feedback-analysis` |
| skill | `ce-setup` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-setup/`；调用 `/ce-setup` |
| skill | `ce-simplify-code` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-simplify-code/`；调用 `/ce-simplify-code` |
| skill | `ce-strategy` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-strategy/`；调用 `/ce-strategy` |
| skill | `ce-sweep` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-sweep/`；调用 `/ce-sweep` |
| skill | `ce-test-browser` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-test-browser/`；调用 `/ce-test-browser` |
| skill | `ce-test-xcode` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-test-xcode/`；调用 `/ce-test-xcode` |
| skill | `ce-work` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-work/`；调用 `/ce-work` |
| skill | `ce-worktree` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/ce-worktree/`；调用 `/ce-worktree` |
| skill | `lfg` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/lfg/`；调用 `/lfg` |
| skill | `wtf` | 3.39.0 / commit `bea80fcea450cae35de947d0e35494c80a62d81d` | https://github.com/EveryInc/compound-engineering-plugin | Claude 配置目录 `skills/wtf/`；调用 `/wtf` |
| skill | `big-pics-little-words` | 0.0.0-git.5ce160a / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | https://github.com/plannotator/effective-html | Claude 配置目录 `skills/big-pics-little-words/`；调用 `/big-pics-little-words` |
| skill | `design-artifact` | 0.0.0-git.5ce160a / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | https://github.com/plannotator/effective-html | Claude 配置目录 `skills/design-artifact/`；调用 `/design-artifact` |
| skill | `html` | 0.0.0-git.5ce160a / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | https://github.com/plannotator/effective-html | Claude 配置目录 `skills/html/`；调用 `/html` |
| skill | `html-diagram` | 0.0.0-git.5ce160a / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | https://github.com/plannotator/effective-html | Claude 配置目录 `skills/html-diagram/`；调用 `/html-diagram` |
| skill | `html-plan` | 0.0.0-git.5ce160a / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | https://github.com/plannotator/effective-html | Claude 配置目录 `skills/html-plan/`；调用 `/html-plan` |
| skill | `html-prototype` | 0.0.0-git.5ce160a / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | https://github.com/plannotator/effective-html | Claude 配置目录 `skills/html-prototype/`；调用 `/html-prototype` |
| skill | `html-wireframe` | 0.0.0-git.5ce160a / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | https://github.com/plannotator/effective-html | Claude 配置目录 `skills/html-wireframe/`；调用 `/html-wireframe` |
| skill | `one-pager` | 0.0.0-git.5ce160a / commit `5ce160a3e76dc1c0f9301f8a1903704ec607636a` | https://github.com/plannotator/effective-html | Claude 配置目录 `skills/one-pager/`；调用 `/one-pager` |

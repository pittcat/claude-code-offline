#!/usr/bin/env python3
"""Generate the user-facing global CLAUDE.md section for bundled tools."""

import json
import sys
from pathlib import Path

BEGIN_NOTE = "本区段由 cc-offline-kit 自动维护；请修改标记外的个人指令，不要手工编辑本区段。"

SUMMARIES = {
    "ce-babysit-pr": "持续照看打开的 PR 直到可合并，并先判断旧 PR 是否仍应保留；用于长期跟进或复活 PR。",
    "ce-bakeoff": "并行发展多个竞争方案、比较并合成胜案；用于重要方案选择不能靠直觉定夺时。",
    "ce-brainstorm": "把模糊或宏大的想法梳理成范围合适、只含需求的统一计划；用于头脑风暴和界定要构建什么。",
    "ce-code-review": "审查指定 diff 或 PR 的缺陷、回归、测试和标准符合性；也可应用本地修复。",
    "ce-commit": "用清晰、能传达价值的提交信息创建 git commit。",
    "ce-commit-push-pr": "提交、推送并打开 PR；也用于撰写或重写 PR 描述。",
    "ce-compound": "把已解决问题沉淀为最低成本的持久知识：测试、lint、编码标准或仓库学习文档。",
    "ce-compound-refresh": "ce-compound 的旧刷新入口别名；仅在旧提示或既有指令点名时使用。",
    "ce-debug": "缺陷和异常慢/失败行为的诊断修复闭环；用于开放式 bug。",
    "ce-doc-review": "按角色视角审查需求、计划或规格文档并改进文档。",
    "ce-dogfood": "对当前分支做免干预、diff 范围的真实浏览器 QA；需要可用浏览器能力。",
    "ce-explain": "基于证据解释某物为何是现状、如何演变或一段工作发生了什么。",
    "ce-handoff": "创建或恢复跨会话交接，让另一个 agent 无需当前会话历史也能继续。",
    "ce-help": "Compound Engineering 导航：定位当前工作在循环中的位置并推荐下一个 skill。",
    "ce-ideate": "生成并评估有根据的创意；用于还没选定方向前的机会探索。",
    "ce-noslop": "重写、检查或起草没有 AI 写作腔且保留事实的文本。",
    "ce-optimize": "用可测量循环优化指定目标：归因成本或比较变体并保留优胜者。",
    "ce-plan": "为软件或非软件多步骤工作创建、分解或深化结构化计划。",
    "ce-polish": "通过用户引导的实时浏览器反馈打磨已可用功能；需要浏览器能力。",
    "ce-pov": "依据项目证据和约束判断外部采纳问题、方案集合或整体文档，也可组织多模型 oracle。",
    "ce-product-pulse": "从已配置信号生成时间窗产品脉搏报告。",
    "ce-promote": "为已发布功能起草发布或推广文案。",
    "ce-proof": "在 Proof 发布、读取、评论或编辑 Markdown；用于 Proof 链接和文档分享。",
    "ce-prototype": "构建一次性原型来回答昂贵且难以靠草图判断的工作方式、手感或表达问题。",
    "ce-resolve-pr-feedback": "集中裁决 PR 反馈、应用有效修复并完成 review 对话；用于已有 PR 评论。",
    "ce-retro": "复盘 agent 在仓库中的工作方式，找出环境性阻力和高价值修复。",
    "ce-retune": "以测量为先，为新模型重调 skill 语料；适合有运行档案的维护场景。",
    "ce-riffrec-feedback-analysis": "把 Riffrec 录屏/语音/笔记等产品反馈分析成缺陷和需求证据。",
    "ce-setup": "检查并修复 Compound Engineering 工具和仓库配置，创建配置、Compound Pack 或标准文档。",
    "ce-simplify-code": "在保持行为的前提下简化代码、复用抽象并清理无价值测试和注释。",
    "ce-strategy": "创建或更新 STRATEGY.md；用于新产品、战略文档或方向/路线图变化。",
    "ce-sweep": "扫描配置的反馈来源（Slack、GitHub Issues，邮件为实验性）并分流新事项。",
    "ce-test-browser": "运行受当前分支或 PR 影响页面的浏览器测试。",
    "ce-test-xcode": "用 XcodeBuildMCP 在模拟器中测试 iOS 应用；仅适用于 Apple/Xcode 环境。",
    "ce-work": "端到端执行计划、规格路径或明确构建请求，实现并做本地验证。",
    "ce-worktree": "创建隔离 git worktree，或把 worktree 接到既有分支、PR、commit。",
    "lfg": "在用户明确要求免干预端到端完成时，串联 Compound Engineering skills 把工作推进到 PR。",
    "wtf": "把上一条消息、指定文件、链接或段落用普通人能懂的直白语言解释清楚。",
    "html": "创建或重构自包含单文件 HTML 成果；用于报告、说明、演示、落地页、工具，并路由到专用 skill。",
    "big-pics-little-words": "用大视觉、少文字的 HTML 解释当前主题，同时保留关键细节。",
    "one-pager": "制作单页 HTML，用大幅视觉和精简文字尽早分享想法或回顾工作。",
    "design-artifact": "为任何 HTML 成果生成贴合主题、项目与受众的创意方向，而不是套用固定风格。",
    "html-wireframe": "制作低保真 HTML 线框图，先验证信息层级、内容、导航、流程和响应式结构。",
    "html-prototype": "制作精致响应式 HTML mockup 或可交互原型，验证真实流程、状态、键盘与响应式行为。",
    "html-diagram": "制作自包含 HTML 图示，表达关系、顺序、拓扑、状态、层级或定量结构。",
    "html-plan": "制作清晰 HTML 计划/路线图，在提升层级和可审阅性的同时保留源材料承诺。",
}

ORDER = {
    "compound-engineering": [
        "ce-help", "ce-setup", "ce-brainstorm", "ce-plan", "ce-work", "lfg", "ce-debug",
        "ce-code-review", "ce-resolve-pr-feedback", "ce-commit", "ce-commit-push-pr", "ce-babysit-pr",
        "ce-worktree", "ce-simplify-code", "ce-optimize", "ce-prototype", "ce-doc-review", "ce-pov",
        "ce-bakeoff", "ce-ideate", "ce-explain", "wtf", "ce-handoff", "ce-compound",
        "ce-compound-refresh", "ce-retro", "ce-retune", "ce-strategy", "ce-noslop", "ce-promote",
        "ce-proof", "ce-product-pulse", "ce-sweep", "ce-riffrec-feedback-analysis", "ce-test-browser",
        "ce-dogfood", "ce-polish", "ce-test-xcode",
    ],
    "effective-html": [
        "html", "design-artifact", "html-wireframe", "html-prototype", "html-diagram", "html-plan",
        "big-pics-little-words", "one-pager",
    ],
}

TITLES = {
    "compound-engineering": "Compound Engineering skills",
    "effective-html": "Effective HTML skills",
}


def load_index(path: Path) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    skills = data.get("skills") or []
    by_collection = {}
    for item in skills:
        by_collection.setdefault(item["collection"], {})[item["name"]] = item
    return {"data": data, "by_collection": by_collection}


def main() -> int:
    if len(sys.argv) != 4:
        print("usage: generate-tool-guide.py <skill-index.json> <output.md> <kit-version>", file=sys.stderr)
        return 2
    index_path = Path(sys.argv[1])
    output_path = Path(sys.argv[2])
    kit_version = sys.argv[3]
    loaded = load_index(index_path)
    by_collection = loaded["by_collection"]
    data = loaded["data"]

    missing = []
    zvec = data["components"]["zvec-grep"]
    zvec_model = zvec["bundled_model"]["reference"]
    ssh_mcp = data["components"]["ssh-mcp"]
    lines = [
        "# cc-offline-kit 随包工具指引",
        "",
        BEGIN_NOTE,
        "",
        f"kit 版本：`{kit_version}`。skills 已安装到当前 Claude 配置目录的 `skills/<name>/`；在 Claude Code 中可用 `/skill-name` 形式显式调用。未标注“需显式调用”的 skills 也会由模型按描述自动选择；标注项为避免副作用或保持人工控制而被上游禁用自动触发。",
        "",
        "## CLI 工具",
        "",
        f"- `cc-kit-rg`：ripgrep `{data['components']['ripgrep']['version']}`，用于在代码库中做高速正则/文本搜索。示例：`cc-kit-rg -n \"TODO|FIXME\" .`。在 `cc` 启动的 Claude Code 会话内，`rg` 会优先解析到随包静态二进制；若命令目录无冲突，安装器也会提供 `rg` 链接。",
        f"- `cc-kit-zg`：zvec-grep `{zvec['version']}`，用于已索引工作区的语义代码搜索、混合检索和调用关系查询；随包本地嵌入模型 `{zvec_model}`，默认 CPU/direct 模式。示例：`cc-kit-zg \"where authentication is validated\"`。只有在用户明确要求创建或重建索引时才运行 `zg --index --embedding {zvec_model}`（索引写入该工作区 `.zvec-grep/`）。在 `cc` 启动的 Claude Code 会话内，`zg` 会优先解析到随包入口；若命令目录无冲突，安装器也会提供 `zg` 链接。",
        f"- `cc-kit-ssh-mcp`：ssh-mcp `{ssh_mcp['version']}`，一个 stdio MCP 服务器，通过本机 OpenSSH 客户端让 Claude 在远程主机上执行命令、保持交互式会话、scp/rsync 同步、读写/编辑/搜索远程文件和建立端口转发。它必须先注册为 MCP 服务器：在 Claude Code 中运行 `claude mcp add ssh-mcp -- cc-kit-ssh-mcp`（或在项目 `.mcp.json` 里写 `command: \"cc-kit-ssh-mcp\"`、`args: []`）。运行时依赖本机 `ssh`/`scp`/`rsync`（`tmux` 可选）和用户 SSH 配置中的目标机与凭据。仅在用户要求对远程主机执行操作时使用。",
        "",
        "## Code Search Strategy",
        "",
        "Use `zg` and `rg` as complementary code search tools.",
        "",
        "- **zg (Semantic Search):** Use for architecture exploration, unknown implementations, cross-module relationships, and understanding unfamiliar code.",
        "- **rg (Exact Search):** Use for exact symbols, function definitions, references, macros, configuration, log messages, and regex matching.",
        "",
        "### Search Rules",
        "",
        "1. Unknown implementation or architecture → start with `zg`.",
        "2. Known symbol, function, macro, or error message → start with `rg`.",
        "3. After `zg` discovery, use `rg` to verify exact definitions and references.",
        "4. Read actual source code before drawing conclusions.",
        "5. For call chains and cross-core communication, verify both sender and receiver implementations.",
        "6. Use `zg --rg` when exhaustive ripgrep-style searching is needed.",
        "7. Never treat semantic search results as proof of actual dependencies or execution paths.",
        "8. Do not automatically create or rebuild indexes; reuse existing indexes and fall back to `rg` when unavailable.",
        "",
        "**Core principle: zg discovers, rg verifies, source code proves.**",
        "",
        "## Claude Code skills",
        "",
    ]
    for collection in ORDER:
        items = by_collection.get(collection)
        if not items:
            missing.append(collection)
            continue
        component = data["collections"][collection]
        lines.append(f"### {TITLES[collection]}（{component['version_label']}）")
        lines.append("")
        for name in ORDER[collection]:
            if name not in items:
                missing.append(f"{collection}/{name}")
                continue
            manual = "（需显式调用）" if items[name].get("disable_model_invocation") else ""
            lines.append(f"- `/{name}`{manual}：{SUMMARIES[name]}")
        lines.append("")
    if missing:
        print("skill index missing expected entries: " + ", ".join(missing), file=sys.stderr)
        return 1
    unexpected = sorted(
        f"{collection}/{name}"
        for collection, items in by_collection.items()
        for name in items
        if name not in ORDER.get(collection, [])
    )
    if unexpected:
        print("skill index has entries missing from guide: " + ", ".join(unexpected), file=sys.stderr)
        return 1

    lines.extend([
        "## 外部服务与工具边界",
        "",
        "- ripgrep、zvec-grep 的随包代码嵌入模型、Effective HTML 以及多数本地规划/审查/重写类 skills 只依赖模型和本地文件，可在断网环境使用。zvec-grep 语义搜索要求工作区已有兼容索引；创建/重建索引是显式写操作。",
        "- zvec-grep 的其他本地嵌入模型、CUDA 插件和远程 embedding 不随包提供；用户显式选择这些能力时需要目标机可达的下载源或内网 embedding 服务及凭据。受影响的是对应模型/加速/远程 embedding 操作，不影响随包代码模型和 `zg --rg`。",
        "- PR、Issue、Slack、Proof、Riffrec、浏览器 QA、Xcode 模拟器和跨模型评审类功能还需要目标机可达的对应服务或本机工具（例如 `gh` 登录、浏览器 MCP/工具、XcodeBuildMCP）。内网没有这些服务时，受影响的是对应具体操作，不影响其他本地 skills。",
        "- ssh-mcp 通过本机 OpenSSH 客户端访问用户指定的远程主机；它不随包提供 SSH 凭据、`ssh`/`scp`/`rsync`/`tmux` 可执行文件或目标机网络，这些都来自目标机和用户自己的 SSH 配置。未注册为 MCP 服务器时不会生效；注册以及目标机的网络可达性是使用前提。",
        "- `git`、项目自身测试命令和编译器按被操作项目需要提供；`cc` 会话会额外把随包 Python、ripgrep、zvec-grep 和 ssh-mcp 放到 PATH 前部。",
    ])
    output_path.write_text("\n".join(lines).rstrip() + "\n", encoding="utf-8")
    print(f"guide={output_path} skills={sum(len(v) for v in by_collection.values())}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

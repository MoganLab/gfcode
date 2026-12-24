# gfcode

[English](README.md)

gfcode 是一款零依赖、兼容 Pi 的 Agent Harness。

gfcode 仅依赖 Goldfish Scheme，连同 Goldfish Scheme 的安装体积也不到 10 MB。它兼容 Pi 的 TUI 使用习惯与 JSONL 会话序列化，可在各种设备上轻量安装运行，也可嵌入 C/C++ 生态的应用中。

## 安装

先安装 [Goldfish Scheme](https://github.com/MoganLab/goldfish)：

```bash
# macOS
brew tap MoganLab/goldfish
brew install goldfish

# Windows（Scoop）
scoop bucket add goldfish https://github.com/MoganLab/scoop-goldfish
scoop install goldfish
```

然后安装最新版 gfcode：

```bash
gf get -g https://github.com/MoganLab/gfcode.git --force
```

通过 HTTP 代理安装（以端口 `7890` 为例）：

```bash
HTTPS_PROXY=http://127.0.0.1:7890 HTTP_PROXY=http://127.0.0.1:7890 gf get -g https://github.com/MoganLab/gfcode.git --force
```

验证：

```bash
gf help | grep pi
```

## 在终端阅读文本文件和 Git 差异

运行 `gf view README.md` 只读查看一个文件，无需启动 Agent。任意文本文件均可阅读：highlight 支持的文件类型自动语法高亮（Markdown、Scheme、Python、C/C++、JavaScript、JSON、YAML 等众多语言），无匹配定义时显示纯文本，二进制文件不支持。

运行 `gf view --ref main` 只读查看相对于 `main` 的差异，新增行标绿，删除行标红。与 `git diff main` 一样，比较范围包括已提交、已暂存和未暂存的改动，不包括未跟踪文件。要只看相对当前提交的改动，可用 `gf view --ref HEAD`。没有差异时，命令直接输出 `No diff.` 并成功退出，不进入阅读器。

差异阅读器一次只显示一个文件。用 `↑` / `↓` 切换文件，上方显示选中文件的差异，下方是带编号的文件列表（最多 5 行）和总统计，例如 `16 files changed, 562 insertions(+), 54 deletions(-)`。用 `j` / `k` 上下滚动当前文件的差异，空格或 `PgDn` 向下翻页，`PgUp` 向上翻页。按 `v` 直接查看选中文件在工作区中的完整内容，高亮规则与直接 `gf view 文件` 一致，再按 `v` 返回该文件的差异。二进制或已删除文件保留差异视图。按 `q`、`Esc` 或 `Enter` 退出。标准输入或输出不是终端时，直接以纯文本输出去除终端控制序列的原文或差异。

你也可以不离开 `gf pi` 直接阅读文件和差异：在交互编辑器中输入 `/view README.md`（或 `/view --ref main`、`/view -h`）。参数与 `gf view` 完全一致，同样的只读阅读器在 TUI 内打开。阅读器在前台运行——不向 Agent 发送消息、不排队任务——因此可以在后台任务运行期间阅读。按 `Esc`（或 `q`）关闭阅读器返回对话；Esc 只关闭阅读器，绝不会中止正在运行的任务。若阅读期间后台发来问卷或确认请求，请求优先显示：阅读器被暂存，回答后阅读器恢复到原来的位置。没有差异时 `/view --ref <ref>` 显示 `No diff.` 提示而不打开阅读器。

## 在交互编辑器中引用路径

在 `gf pi` 中输入 `@名称`，可从启动目录搜索文件。第一次 Enter 把所选路径填入编辑器，再按 Enter 才发送文字。这里插入的是路径引用，不像 CLI 附件那样读取文件内容。递归搜索需要本机安装 `fd`（部分发行版名为 `fdfind`）；普通 Tab 补全当前层路径不依赖 `fd`，也可用于 `!` 和 `!!` 命令。搜索或菜单打开时，Esc 只取消补全，不中断 agent。

编辑器需要提供 `editor-replace-range!` 的 Goldfish（最低已验证修订 `b045280c7`，原版 18.11.72 不支持）。

## 快捷切换模型

在 `gf pi` 中，`/model` 会打开模型选择器。若想更快地切到 `all-in-one` 链，可使用无参数快捷命令 `/fast` 和 `/best`：一次回车即切换，不打开选择器。

| 命令    | 目标              |
| ------- | ----------------- |
| `/fast` | `all-in-one/fast` |
| `/best` | `all-in-one/best` |

两者复用与 `/model` 相同的切换路径，底栏立即更新，下一次请求使用新模型。若目标链未配置，gfcode 会闪现提示你运行 `gf pi config` 配置该链，并保持当前模型。请在 `gf pi config` 中设置 `all-in-one` 供应商及其 `fast` / `best` 链。

## 计划模板

输入 `/plan` 或运行 `gf pi --plan` 进入规划态；不加 `--plan` 时 `gf pi` 默认以普通对话态启动。不同用户写计划时使用的自然语言和组织内容的习惯各不相同，因此 gfcode 不内置 `plan.md` 模板。你可以用自己习惯的语言编写 Markdown，通过标题和简短说明告诉模型要写什么、怎么组织。[本仓库的中文模板](.gf/agent/plan.md) 仅是本项目的配置。

`/plan` 只接受 `--auto`、`--quit`、`--do` 三个独立选项，`/plan` 后的任何附加文本都会报错且不改变当前状态。请先进入规划态，再把任务作为独立消息输入。`gf pi --plan` 在启动时进入规划态，`--plan` 后的位置参数由通用 CLI 初始消息机制处理，不由 `--plan` 自身消费，因此 `gf pi --plan "设计登录系统"` 仍会提交该文本作为第一条消息。

`--plan` 进入手动规划态（预览与决策菜单）；`--plan --auto` 进入自动规划态（不提问、直接执行）。`--auto` 仍需配合 `--plan` 使用。

规划态生成有效计划或手动 `/plan` 时先只读预览 `plan.md`，阅读后按 Enter 进入决策菜单：Execute 执行、Exit 仅退出规划、Stay 留在规划态、Save plan.md as: 把计划全文另存到指定 `.md` 文件。选择 Save plan.md as: 后输入路径，保存成功后退出规划态（不执行）；Esc 取消返回菜单。路径支持绝对/相对与 `~`，相对路径按会话工作目录解析，缺省的父目录会自动创建；文件已存在时会先确认覆盖，写入失败只提示并可重新输入。另存只保存当前预览的版本，不记住路径，后续计划不会自动覆盖该文件。执行期间用 `/plan` 回看时同样可在菜单中选择 Save plan.md as:，保存后返回对话、不中断后台任务。

规划过程中 `/plan` 切换到普通规划态、`/plan --auto` 切换到自动规划态；`/plan --quit` 退出规划阶段。每个选项独立使用，组合使用或附加文本都会报错。重复输入当前模式会保留已有计划并保持规划态。模型仍在生成时也可以切换或退出：状态栏（`📝 plan` / `📝 plan --auto`）立即刷新，实际行为（活动工具与提示词）在下一个检查点（轮次之间，或当前生成的计划完成时）生效，不会中断、不自动执行正在生成的回复。切换会保留已有计划、待办进度与手动选择的模型。

执行计划期间输入无参数 `/plan` 会只读回看当前计划全文，后台任务继续运行。阅读后按 Enter 在返回对话与暂停重新规划之间选择：返回与 Esc 都不中止任务；选择暂停会先停止当前执行，再恢复只读规划态，梳理工作区改动与剩余步骤，并通过问卷询问如何调整计划，根据回答重新生成计划。

`/plan --do` 手动打开已保存计划的预览与决策菜单，与规划态已有计划时重复 `/plan` 走同一条链路：阅读后可选择执行、仅退出、继续规划或另存计划。当生成计划后预览没有出现时可用它补触发。当前尚无已保存计划时只提示“计划没有生成”，不调用模型、不执行。执行态请用无参数 `/plan` 回看。`/plan --do` 需在空闲时使用；模型仍在生成时只提示等待，不排队、不派发。

进入规划态时优先使用 `all-in-one/best`，链缺失或为空时使用当前模型。规划或执行期间可用 `/model` 切换模型，底栏立即更新，下一次请求、后续细化与自动续轮都会使用你选的模型，阶段默认链不再覆盖；该选择在当前阶段内持续生效，退出或完成计划后才重置。执行和自动续轮优先使用 `all-in-one/fast`，链缺失或为空时使用**进入规划态前**的模型。退出或完成计划后恢复到你最后选择的模型。选链只检查配置中是否有节点，不探活。

规划态按以下顺序查找模板，只使用第一份可读取且不全为空白的文件：

1. 项目模板：会话工作目录下的 `.gf/agent/plan.md`。
2. 用户模板：默认是 `~/.gf/agent/plan.md`。可用 `GF_CONFIG_DIR` 指定 `plan.md` 所在目录，未设置时也可用 `PI_CODING_AGENT_DIR`。

两份模板不会合并。都不可用时，仍可照常规划。模板示例：

```markdown
## 目标
描述用户能看到的行为变化。

## 验证方法
给出测试命令和预期结果。

Plan:
1. 写明要改动的文件和具体行为。
2. 验证改动结果。
```

预览展示计划全文，执行跟踪只使用末尾的步骤列表。请让 `Plan:` 独占一行，保留英文和半角冒号。下面用 `1.`、`2.` 依次编号，句点后加空格，每步一行，步骤内容可以用中文。gfcode 会提示模型填写已有的步骤列表；如果模板没有这个区块，就在末尾补上。

## 代码审查

在交互界面输入 `/review`，或使用 `gf pi --review`（`--code-review` 仍作为别名保留）。未显式指定文件时，审查本次变更（默认 `git diff main`），即只报告本次变更引入的问题，不报告与本次变更无关的历史问题；显式指定文件路径时则审查这些文件本身。用 `--ref main`（默认）、`--ref HEAD`、`--ref HEAD~3` 选择比较范围，`--staged` 只审已暂存改动。交互式 `/review` 在 `all-in-one` 配置了非空 `best` 链时默认使用 `all-in-one/best`（未配置时沿用当前模型）；审查过程（含 `/review --auto`）中可用 `/model` 切换模型：页脚立即更新，后续请求使用所选模型（即使切回进入前模型或连续切换也以最后一次选择为准），不破坏审查轮的只读约束与修复轮的可写会话；退出审查（含中止或失败）时整条命令统一恢复进入前的模型。若在最后一条审查请求即将结束时才确认切换、尚未来得及生效，退出恢复时会给出可见提示。命令行 `--review` 保持使用当前模型。审查可用 Bash 查看差异与上下文；如需修改、构建或运行会写文件的测试，请在原工作区之外创建包含待审改动的临时副本，不要把改动同步回原件。

审查期间 `write` 和 `edit` 不允许修改原工作区；Windows 上审查会禁用这两个工具。Bash 没有文件系统隔离，不写入原工作区是给模型的指令，而不是系统强制的权限限制。

变更较小时 `/review` 会把完整 diff 直接放进提示词；diff 过大时改为内嵌变更文件清单与准确的比较范围，要求模型通过 Bash 分文件、分段读取剩余 diff，覆盖全部变更文件后再报告，不能把部分审查表述为完整审查。没有变更时直接提示无变更，不启动模型审查。

使用 `/review --auto` 或 `gf pi --review --auto` 可自动修复审查发现的问题。只自动修复 `CRITICAL` 和 `HIGH` 级别，`MEDIUM` 和 `INFO` 仅报告。每轮先执行只读审查，再退出只读 guard 叠加层，将选中的问题按现有“逐项核实、验证并单独 commit”提示词交给正常可写会话修复；修复完成后自动重新获取同一比较范围的最新变更并发起下一轮审查（自动复审保持原始审查模式，不会退化为文件审查）。最多执行 5 次修复、6 次审查：第 5 次修复后必定执行第 6 次复审，届时仍未清零的 `CRITICAL`/`HIGH` 只报告、不再修复。任一轮没有 `CRITICAL`/`HIGH`、审查或修复请求失败、审查输出非结构化 JSON 或用户中止时，循环提前停止。也支持 `/review --auto --staged` 或 `/review --auto --ref HEAD~3` 覆盖默认 `main` 基准。

## 配置

### 排查 TUI 启动慢

平时只想看耗时：在 Bash 或 Zsh 中设置 `export PI_STARTUP_TIME=on`，再运行 `gf pi`。首帧绘制完成后，TUI 会按 `阶段: N ms` 显示各阶段和 `time-to-first-frame`，不会因此写启动剖析日志。用 `unset PI_STARTUP_TIME` 关闭显示。

落盘由独立开关控制，默认关闭。需要时可与显示开关同时使用，也可只记录文件：

```bash
PI_STARTUP_PROFILE=on gf pi
```

首帧绘制完成后即可查看 `~/.gf/agent/logs/pi-startup-YYYY-MM-DD.log` 中的 `time-to-first-frame` 和各阶段耗时（毫秒），不必退出 TUI。上述开关只对这次启动有效。若之前用 `export` 长期开启，可用 `unset PI_STARTUP_PROFILE` 恢复默认。仅 `on`、`1`、`true`、`yes` 表示开启（忽略大小写和首尾空白）；其他值均不写启动剖析日志。此开关不影响普通运行日志 `PI_LOG`。

### 一键登录

目前仅 **Kimi Coding** 支持 OAuth 登录：

```bash
gf pi auth login --provider kimi-coding --oauth
```

其他供应商可以使用 API Key 登录：

```bash
gf pi auth login --provider <provider> --key <key>
```

也可以运行 `gf pi`，通过交互式 `/login` 命令选择 OAuth 或 API Key 登录。

### 交互式配置

使用配置界面启停供应商和模型，或设置特殊的 `all-in-one` 供应商。`all-in-one` 可以将多个模型组成故障切换链：

```bash
gf pi config
```

例如，当前 Coding Plan 额度用完后，`all-in-one` 可以自动切换到链中的下一个可用模型，无需中断当前会话。

---

## 面向 Agent 的模型配置

gfcode 内置 Google Gemini、Anthropic Claude、Kimi Coding、DeepSeek、MiniMax、Z.AI GLM、OpenCode 和 Qwen Token Plan 的模型，也支持本地 Ollama 模型。

列出全部内置及自定义模型和启用状态：

```bash
gf pi --list-models
gf pi --list-models gemini  # 可选的搜索关键词
```

### API Key 环境变量

非交互式配置可设置供应商对应的环境变量：

| 供应商               | 环境变量                                                                 |
| -------------------- | ------------------------------------------------------------------------ |
| `google`             | `GEMINI_API_KEY`                                                         |
| `anthropic`          | `ANTHROPIC_API_KEY`                                                      |
| `kimi-coding`        | `KIMI_API_KEY`                                                           |
| `deepseek`           | `DEEPSEEK_API_KEY`                                                       |
| `minimax-cn`         | `MINIMAX_CN_API_KEY` 或 `MINIMAX_API_KEY`                                |
| `zai-coding-cn`      | `ZAI_CODING_CN_API_KEY`、`ZAI_API_KEY`、`GLM_API_KEY` 或 `ZHIPU_API_KEY` |
| `opencode`           | `OPENCODE_API_KEY` 或 `OPENCODE_GO_API_KEY`                              |
| `qwen-token-plan-cn` | `QWEN_TOKEN_PLAN_TEAM_CN_API_KEY` 或 `QWEN_TOKEN_PLAN_CN_API_KEY`        |

设置环境变量后再运行 `gf pi`。

### 自定义供应商和模型

配置位于 `~/.gf/agent`。以下示例通过 Google Vertex AI 的 OpenAI 兼容端点，在内置 `google` 供应商中添加 DeepSeek V4.1 Flash。

将模型 ID 添加到 `~/.gf/agent/models/google.json`：

```json
{
  "models": ["deepseek-ai/deepseek-v4.1-flash-1017-maas"]
}
```

创建 `~/.gf/agent/models/google/deepseek-ai/deepseek-v4.1-flash-1017-maas.json`，并将 `<PROJECT_ID>` 替换为你自己的项目 ID：

```json
{
  "id": "deepseek-ai/deepseek-v4.1-flash-1017-maas",
  "name": "DeepSeek V4.1 Flash",
  "baseUrl": "https://aiplatform.googleapis.com/v1/projects/<PROJECT_ID>/locations/us-central1/endpoints/openapi/chat/completions",
  "api": "openai-completions",
  "headers": {
    "x-goog-api-key": "${API_KEY}"
  },
  "reasoning": true,
  "thinkingLevelMap": {
    "minimal": null,
    "low": "low",
    "medium": null,
    "high": "high",
    "max": "max"
  },
  "input": ["text", "image"],
  "cost": {
    "input": 0.3,
    "output": 1.2,
    "cacheRead": 0.006,
    "cacheWrite": 0
  },
  "contextWindow": 1000000,
  "maxTokens": 384000,
  "compat": {
    "supportsStore": false,
    "supportsDeveloperRole": false,
    "maxTokensField": "max_tokens",
    "requiresReasoningContentOnAssistantMessages": true,
    "thinkingFormat": "deepseek",
    "supportsStrictMode": true
  }
}
```

保存 API Key，然后运行模型：

```bash
gf pi auth login --provider google --key <key>
gf pi --provider google --model deepseek-ai/deepseek-v4.1-flash-1017-maas
```

如需新增供应商，创建包含 `baseUrl` 和 `api` 的 `models/<provider>.json`，再将其 ID 添加到 `models/providers.json`。支持 `openai`（OpenAI 兼容）、`anthropic` 和 `google` 协议。每个模型在 `models/<provider>/` 下使用独立的 JSON 文件配置；模型 ID 含 `/` 时使用对应的子目录。

### 模型白名单

`~/.gf/agent/models/providers.json` 是供应商白名单：文件存在且非空时，只启用列出的供应商。`models/<provider>.json` 中的 `models` 数组是该供应商的模型白名单，仅启用列出的模型，并按数组顺序展示。

可以通过 `gf pi config` 交互式启停供应商和模型，也可以直接编辑这些 JSON 文件。

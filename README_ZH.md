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

### 自动上下文压缩

自动压缩在 `~/.gf/agent/settings.json` 的 `compaction` 字段中配置，可用 `--no-auto-compact` 临时禁用。未显式设置 `reserveTokens` 时，上下文窗口达到 `260 × 1024`（266,240）tokens 的模型默认在 **50% 水位**触发自动压缩（例如 272k 窗口在 136,000 tokens 触发）；更小的窗口（包括 256,000 和 262,144）沿用 `contextWindow - 16384` 的预留规则。

显式设置 `"compaction": {"reserveTokens": N}` 时始终以配置为准，在用量严格超过 `contextWindow - N` 时触发（例如设为 `16384` 可让大窗口接近上限再压缩）；`keepRecentTokens` 默认保留最近 `20000` tokens 的消息。

### 模型白名单

`~/.gf/agent/models/providers.json` 是供应商白名单：文件存在且非空时，只启用列出的供应商。`models/<provider>.json` 中的 `models` 数组是该供应商的模型白名单，仅启用列出的模型，并按数组顺序展示。

可以通过 `gf pi config` 交互式启停供应商和模型，也可以直接编辑这些 JSON 文件。

## 插件

规划模式详见 [plan/README\_ZH.md](plan/README_ZH.md)。

代码审阅详见 [review/README\_ZH.md](review/README_ZH.md)。

交互式问卷详见 [question/README\_ZH.md](question/README_ZH.md)。

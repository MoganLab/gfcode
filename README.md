# gfcode: A Pi-compatible Coding Agent

[中文](README_ZH.md)

gfcode is a zero-dependency Agent Harness compatible with Pi.

It requires only Goldfish Scheme, with a combined installation size of less than 10 MB. Compatible with Pi's TUI conventions and JSONL session serialization, gfcode runs lightweight installations on any device and can be embedded in C/C++ applications.

## Installation

First install [Goldfish Scheme](https://github.com/MoganLab/goldfish):

```bash
# macOS
brew tap MoganLab/goldfish
brew install goldfish

# Windows (Scoop)
scoop bucket add goldfish https://github.com/MoganLab/scoop-goldfish
scoop install goldfish
```

Then install the latest gfcode version:

```bash
gf get -g https://github.com/MoganLab/gfcode.git --force
```

Using an HTTP proxy (port `7890` in this example):

```bash
HTTPS_PROXY=http://127.0.0.1:7890 HTTP_PROXY=http://127.0.0.1:7890 gf get -g https://github.com/MoganLab/gfcode.git --force
```

Verify:

```bash
gf help | grep pi
```

## Read text files and Git diffs in the terminal

`gf view README.md` opens a file in a read-only viewer without starting the agent. Any text file is accepted: when highlight supports the file type, syntax highlighting is applied automatically (Markdown, Scheme, Python, C/C++, JavaScript, JSON, YAML, and many more); otherwise the file is shown as plain text. Binary files are not supported.

`gf view --ref main` shows a highlighted diff against `main`. Like `git diff main`, it includes committed, staged, and unstaged changes but not untracked files. Use `--ref HEAD` to see just the tracked changes since the latest commit. If there are no differences, the command prints `No diff.` and exits successfully without opening the viewer.

The diff viewer shows one file at a time. Use `↑` / `↓` to switch files; the top area shows the selected file's diff and the bottom shows a numbered file list (at most five rows) plus a total change summary such as `16 files changed, 562 insertions(+), 54 deletions(-)`. Scroll the file diff with `j` / `k`, page down with Space or `PgDn`, and page up with `PgUp`. Press `v` to view the selected file in full from the working tree with the same syntax highlighting as opening it directly, and press `v` again to return to its diff. Binary or deleted files keep the diff view. Press `q`, `Esc`, or `Enter` to quit. If either stdin or stdout is not a terminal, the command prints the file source or diff as plain text with terminal control sequences removed.

You can also read files and diffs without leaving `gf pi`: type `/view README.md` (or `/view --ref main`, `/view -h`) in the interactive editor. The arguments match `gf view` exactly, and the same read-only reader opens inside the TUI. The reader runs in the foreground — it does not send messages to the agent or queue tasks — so you can read while a task runs in the background. Press `Esc` (or `q`) to close the reader and return to the conversation; `Esc` only closes the reader and never aborts the running task. If a background questionnaire or confirmation request arrives while the reader is open, it takes priority: the reader is suspended, the request is shown, and the reader is restored at the same position after you answer. With no differences, `/view --ref <ref>` shows a `No diff.` flash instead of opening the reader.

## Paths in the interactive editor

In `gf pi`, type `@name` to search from the launch directory. Enter accepts a file into the editor; press Enter again to send the text. This is a path reference, not a CLI attachment: it does not read the file. Install `fd` (`fdfind` on some distributions) for recursive search. Tab completes local paths without `fd`, including in `!` and `!!` commands. Escape dismisses a pending search or menu without aborting the agent.

The editor requires Goldfish with `editor-replace-range!` (minimum verified revision `b045280c7`; stock 18.11.72 is insufficient).

## Quick model switching

In `gf pi`, `/model` opens the model selector. To switch to the `all-in-one` chains faster, use the parameter-free shortcuts `/fast` and `/best` — one Enter switches immediately, without opening the selector:

| Command | Target            |
| ------- | ----------------- |
| `/fast` | `all-in-one/fast` |
| `/best` | `all-in-one/best` |

Both reuse the same model switch path as `/model`, so the footer updates immediately and the next request uses the new model. If the target chain is not configured, gfcode shows a flash telling you to run `gf pi config` to configure it and keeps the current model. Set up the `all-in-one` provider and its `fast` / `best` chains there.

## Plan templates

Enter plan mode with `/plan` or `gf pi --plan`. By default `gf pi` starts in normal chat mode. People write plans in different languages and organize them differently, so gfcode has no built-in `plan.md` template. Write your own in Markdown, using the language, headings, and instructions you want the model to follow. [This repository’s Chinese template](.gf/agent/plan.md) applies only to this project.

`/plan` only accepts the options `--auto`, `--quit`, and `--do`; any extra text after `/plan` is rejected with an error and changes nothing. Enter plan mode first, then type the task as a separate message. `gf pi --plan` enters plan mode at startup; positional arguments after `--plan` are handled by the normal CLI initial-message mechanism, not by `--plan` itself, so `gf pi --plan "design a login system"` still submits that text as the first message.

`--plan` enters manual plan mode (preview and decision menu); `--plan --auto` enters autoplan (no questions, execute automatically). `--auto` requires `--plan`.

When a valid plan is generated or you run `/plan` in plan mode, gfcode previews `plan.md` read-only first; press Enter to open the decision menu: Execute, Exit plan mode, Stay in plan mode, or Save plan.md as:. Choose Save plan.md as: to type a path and write the full plan to a `.md` file. On a successful save, plan mode exits without executing; Esc cancels and returns to the menu. Paths may be absolute, relative (resolved against the session working directory), or start with `~`; missing parent directories are created. If the file already exists, gfcode asks you to confirm the overwrite; a write failure only shows a message and lets you retry. Saving writes the previewed snapshot only — it does not remember the path, and later plans do not overwrite that file. During execution, `/plan` review offers the same Save plan.md as: option; saving returns to the conversation without interrupting the background task.

During planning, `/plan` switches to regular plan mode and `/plan --auto` switches to autoplan; `/plan --quit` exits plan mode. Each of these is a standalone option — combining them or adding extra text is rejected. A repeat of the current mode keeps the existing plan and stays in plan mode. You can switch or quit while the model is still generating: the status bar (`📝 plan` / `📝 plan --auto`) updates immediately, while the underlying behavior (active tools and prompts) applies at the next checkpoint (between turns, or when the generated plan finishes) and never interrupts or auto-executes the in-flight generation. Switching keeps the existing plan, todo progress, and your manual model selection.

While a plan is executing, `/plan` with no argument opens a read-only review of the full plan; the background task keeps running. Press Enter to choose between returning to the conversation and pausing to re-plan: both Return and Esc leave the task untouched. Choosing pause stops the current execution, returns to read-only plan mode, reviews the workspace changes and remaining steps, and asks via a questionnaire how to adjust the plan, then regenerates it from your answer.

`/plan --do` manually opens the preview and decision menu for the saved plan, the same flow used when `/plan` is repeated in plan mode with a plan already generated: read the plan, then choose to execute, exit, stay, or save a copy. Use it when the preview did not appear after a plan was generated. If no plan has been saved yet, it only reports that no plan has been generated — it does not call the model or execute anything. During execution, use bare `/plan` to review the plan instead. `/plan --do` must be used while idle; if the model is still generating, it asks you to wait and does not queue anything.

Planning starts with `all-in-one/best` if it has nodes, or your current model otherwise. Use `/model` during planning or execution to switch models. The footer updates immediately, and the next request, subsequent refinements, and automatic follow-ups use your selection; the stage's default chain no longer overrides it. The selection persists for the current stage and only resets when you exit or complete the plan. Execution and automatic follow-ups prefer `all-in-one/fast`; if it is missing or empty, they use the model selected **before** you entered plan mode. Exiting or completing the plan returns to your latest selection. Chain selection checks for configured nodes without probing them.

In plan mode, gfcode uses the first readable, non-blank template in this order:

1. `.gf/agent/plan.md` in the session’s working directory.
2. `~/.gf/agent/plan.md` for your user account. `GF_CONFIG_DIR` or, if unset, `PI_CODING_AGENT_DIR` can override the directory containing `plan.md`.

Templates are not merged. If neither is usable, planning works without a template. Here is a minimal template:

```markdown
## Goal
Describe the behavior the user should see.

## Verification
Give the test command and the expected result.

Plan:
1. Describe the change and where to make it.
2. Verify the result.
```

The preview shows the whole plan. To track execution, end the plan with `Plan:` on its own line, followed by one numbered step per line. Use `1.`, `2.`, and so on, with a space after the period. Keep `Plan:` in English even if the steps are in another language. The model is asked to fill in this list once or add it if your template omits it.

## Code Review

Use `/review` in interactive mode or `gf pi --review` from the command line (`--code-review` remains an alias). Without explicit file paths, review inspects the changes introduced by this diff (defaults to `git diff main`), reporting only issues introduced by these changes rather than pre-existing issues in unchanged code; when you name file paths explicitly, review inspects those files themselves. Choose the comparison range with `--ref main` (the default), `--ref HEAD`, or `--ref HEAD~3`; use `--staged` to review only staged changes. Interactive `/review` defaults to `all-in-one/best` when that chain is configured with nodes (otherwise it keeps your current model). You can switch models during review (including `/review --auto`) with `/model`; the footer updates immediately, and subsequent requests use your selection (even if you switch back to the entry model or issue switches in quick succession), without breaking review rounds' read-only guard or fix rounds' writable sessions. Your model is restored once when the review command finishes (or is aborted or fails). If a switch is confirmed at the very end of the last review request before it can take effect, review shows a notice that it restored your original model. The CLI `--review` flag keeps using the current model. The reviewer can use Bash to inspect changes and context. To edit, build, or run tests that may write files, use a temporary copy outside the original workspace that includes the changes under review. Do not copy changes back.

The `write` and `edit` tools cannot target the original workspace during review. On Windows, both tools are disabled during review. Bash is not sandboxed: the instruction not to modify the original workspace is not a filesystem permission restriction.

For a small diff, `/review` inlines the full unified diff in the prompt; when the diff is too large it instead lists every changed file with the exact comparison range and asks the model to read the remaining diff in chunks over Bash, covering every changed file before reporting rather than presenting a partial review as complete. When there are no changes, `/review` reports that and does not start a model review.

Use `/review --auto` or `gf pi --review --auto` to fix review findings automatically. Only `CRITICAL` and `HIGH` findings are auto-fixed; `MEDIUM` and `INFO` findings are reported only. Each round runs a read-only review, then exits the read-only guard overlay and sends the selected findings to a normal writable session using the standard per-finding verify-and-commit fix prompt. After each fix round, code re-collects the latest diff for the same comparison range and starts the next review (auto re-review keeps the original review mode and does not fall back to file review). There are at most 5 fix rounds and 6 reviews in total: the fifth fix is always followed by a final review, and any remaining `CRITICAL`/`HIGH` findings at that point are reported without further fixes. The loop also stops early when no `CRITICAL`/`HIGH` findings remain, when a review or fix request fails, when review output is not structured JSON, or on user abort. Auto-fix also supports `--staged` and `--ref` (`/review --auto --ref HEAD~3`), which override the default `main` comparison.

## Configuration

### Diagnose slow TUI startup

To see timings without writing a startup log, set `export PI_STARTUP_TIME=on` in Bash or Zsh and run `gf pi`. Once the first frame is drawn, the TUI shows `phase: N ms` for each stage and `time-to-first-frame`. Use `unset PI_STARTUP_TIME` to hide the report.

File logging is independent and off by default. Enable it alongside the display or on its own:

```bash
PI_STARTUP_PROFILE=on gf pi
```

Once the first frame is drawn, `~/.gf/agent/logs/pi-startup-YYYY-MM-DD.log` contains `time-to-first-frame` and individual phase timings in milliseconds. You do not need to exit the TUI. The command above enables profiling for this launch only. If you previously exported the variable, run `unset PI_STARTUP_PROFILE` to restore the default. Only `on`, `1`, `true`, and `yes` enable profiling (case-insensitive, ignoring surrounding whitespace). This switch does not affect regular `PI_LOG` logging.

### One-command Login

Currently, only **Kimi Coding** supports OAuth login:

```bash
gf pi auth login --provider kimi-coding --oauth
```

For other providers, use an API key:

```bash
gf pi auth login --provider <provider> --key <key>
```

You can also run `gf pi` and use the interactive `/login` command to choose OAuth or API key login.

### Interactive Configuration

Use the configuration UI to enable providers and models, or to set up the special `all-in-one` provider, which combines models into failover chains:

```bash
gf pi config
```

For example, when your current Coding Plan reaches its usage limit, `all-in-one` can automatically switch to the next available model in the chain without interrupting the session.

---

## Model Configuration for Agents

gfcode provides built-in models from Google Gemini, Anthropic Claude, Kimi Coding, DeepSeek, MiniMax, Z.AI GLM, OpenCode, and Qwen Token Plan. Local Ollama models are also supported.

List all built-in and custom models with their activation status:

```bash
gf pi --list-models
gf pi --list-models gemini  # Optional search term
```

### API Key Environment Variables

For non-interactive setup, configure an API key using the corresponding environment variable:

| Provider             | Environment variable                                                      |
| -------------------- | ------------------------------------------------------------------------- |
| `google`             | `GEMINI_API_KEY`                                                          |
| `anthropic`          | `ANTHROPIC_API_KEY`                                                       |
| `kimi-coding`        | `KIMI_API_KEY`                                                            |
| `deepseek`           | `DEEPSEEK_API_KEY`                                                        |
| `minimax-cn`         | `MINIMAX_CN_API_KEY` or `MINIMAX_API_KEY`                                 |
| `zai-coding-cn`      | `ZAI_CODING_CN_API_KEY`, `ZAI_API_KEY`, `GLM_API_KEY`, or `ZHIPU_API_KEY` |
| `opencode`           | `OPENCODE_API_KEY` or `OPENCODE_GO_API_KEY`                               |
| `qwen-token-plan-cn` | `QWEN_TOKEN_PLAN_TEAM_CN_API_KEY` or `QWEN_TOKEN_PLAN_CN_API_KEY`         |

Set the environment variable before running `gf pi`.

### Custom Providers and Models

Configuration is stored under `~/.gf/agent`. The following example adds DeepSeek V4.1 Flash through Google Vertex AI's OpenAI-compatible endpoint to the built-in `google` provider.

Add the model ID to `~/.gf/agent/models/google.json`:

```json
{
  "models": ["deepseek-ai/deepseek-v4.1-flash-1017-maas"]
}
```

Create `~/.gf/agent/models/google/deepseek-ai/deepseek-v4.1-flash-1017-maas.json`. Replace `<PROJECT_ID>` with your own project ID:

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

Save the API key and run the model:

```bash
gf pi auth login --provider google --key <key>
gf pi --provider google --model deepseek-ai/deepseek-v4.1-flash-1017-maas
```

For a completely new provider, create `models/<provider>.json` with `baseUrl` and `api`, then add its ID to `models/providers.json`. Supported protocols are `openai` (OpenAI-compatible), `anthropic`, and `google`. Each model is defined in its own JSON file under `models/<provider>/`; use subdirectories when the model ID contains `/`.

### Model Whitelist

`~/.gf/agent/models/providers.json` is the provider whitelist. If it exists and is non-empty, only listed providers are enabled. The `models` array in `models/<provider>.json` is the model whitelist for that provider; only listed models are enabled and shown in that order.

Use `gf pi config` to enable or disable providers and models interactively, or edit these JSON files directly.

# Plan templates

[中文](README_ZH.md)

Enter plan mode with `/plan` or `gf pi --plan`. By default `gf pi` starts in normal chat mode. People write plans in different languages and organize them differently, so gfcode has no built-in `plan.md` template. Write your own in Markdown, using the language, headings, and instructions you want the model to follow. [This repository’s Chinese template](../.gf/agent/plan.md) applies only to this project.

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

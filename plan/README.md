# Plan mode

[中文](README_ZH.md)

Plan is built into gfcode. Use it to explore the code and review a proposed set of changes before deciding whether to make them. Once work starts, you can track progress or pause to change the plan.

## Review a plan before running it

In `gf pi`, send this command on its own:

```text
/plan
```

Describe the task in your next message. For example:

```text
Paginate the search results, show 20 results per page, and add tests.
```

Plan looks at the relevant code and asks questions if needed. When the plan is ready, you’ll see a read-only preview of `plan.md`. Scroll with `↑` / `↓` and press `Tab` to switch between half screen and full screen. **Pressing `Enter` opens a menu. It doesn’t start execution.**

| What you want to do                                    | Choose                                |
| ------------------------------------------------------ | ------------------------------------- |
| Start making changes and track progress                | **Execute the plan (track progress)** |
| Return to normal chat without running the plan         | **Exit plan mode without executing**  |
| Revise the plan before deciding                        | **Stay in plan mode**                 |
| Save a Markdown copy and exit without running the plan | **Save plan.md as:**                  |

For example, choose **Stay in plan mode** and send “Just add Previous and Next buttons. No need to jump to a specific page.” Plan revises the proposal and asks you to review it again.

From your terminal, you can start plan mode and send the task in one command:

```bash
gf pi --plan "Paginate the search results, show 20 results per page, and add tests."
```

`gf pi` starts in normal chat by default. Unlike the terminal command, the interactive `/plan` command doesn’t accept a task description. It takes at most one option: `--auto`, `--quit`, or `--do`. Extra text or combined options produce an error without changing your mode.

## Plan and run automatically

In `gf pi`, send `/plan --auto`, then send the task as a separate message. Or run this in your terminal:

```bash
gf pi --plan --auto "Paginate the search results, show 20 results per page, and add tests."
```

> **Automatic mode skips clarification and approval. It starts executing the generated plan immediately and may change files in your workspace.** To review the plan first, use `/plan` or `gf pi --plan`.

Automatic mode applies only to this planning session. While planning, enter `/plan` to switch back to manual approval or `/plan --auto` to switch to automatic mode. Switching keeps the existing plan, progress, and your model selection. To leave plan mode, enter `/plan --quit`.

You can switch or quit while the model is responding. The status bar updates immediately without interrupting the response. The change takes effect between turns or when the current response finishes.

## Check progress or change course

Once execution starts, a checklist appears above the editor. Plan works through the remaining steps without waiting for you to say “continue” after each one. If it needs more information, it resumes when you answer.

- **Check progress:** enter `/todos` to see the full checklist. Press `Enter` or `Esc` to return to the conversation.
- **Read the full plan:** enter `/plan`. Work continues in the background. Press `Enter` to open the menu, then choose to return or press `Esc` in the menu. Neither stops the task. You can also save a copy here.
- **Change the approach:** choose **Pause execution and return to plan mode** in that menu. Plan stops the current task, checks what’s changed in the workspace and what’s left to do, then asks how you’d like to proceed. Answer the questionnaire to get a revised plan for approval.

## Save the plan as a Markdown file

Choose **Save plan.md as:** in the menu after the preview. Enter a path ending in `.md`, such as `docs/search-pagination.md`. Saving during planning exits plan mode without running the plan. Saving during execution leaves the background task running.

Relative paths start at the session’s working directory. Absolute paths and `~` also work. gfcode creates missing parent directories and asks before overwriting an existing file. If saving fails, you can retry. Press `Esc` while entering the path to cancel.

You get the full plan as it appeared in the preview. gfcode doesn’t remember the path, so later revisions won’t automatically overwrite your copy.

## Customize the plan template

You don’t need a template to use Plan. If you want every plan to include a goal and a way to verify the result, put this in your project’s `.gf/agent/plan.md`:

```markdown
## Goal
Describe the behavior the user should see.

## Verification
Give the test command and the expected result.

Plan:
1. Describe the change and where to make it.
2. Verify the result.
```

The preview shows the whole plan, but progress tracking uses only the numbered list at the end. Keep `Plan:` in English on its own line. Put each step on a separate line starting with `1.`, `2.`, and so on, with a space after the period. The steps can be in any language. If you omit the list, gfcode asks the model to add it at the end.

gfcode has no built-in template and doesn’t write generated plans back to your template. Use your own language and headings, or see [this repository’s Chinese template](../.gf/agent/plan.md) for an example. Plan uses the first readable, non-blank template in this order, without merging them:

1. **Current project:** `.gf/agent/plan.md` in the session’s working directory.
2. **All projects:** `~/.gf/agent/plan.md` by default. Set `GF_CONFIG_DIR` to override the directory containing `plan.md`. If unset, `PI_CODING_AGENT_DIR` can override it instead.

## Common questions

### How do I reopen the preview?

Once the model has finished responding, enter `/plan --do` in plan mode. It opens the preview and menu. **It doesn’t run the plan.** If there’s no plan yet, it tells you without calling the model. If the model is busy, the command won’t queue up, so try again later. During execution, use `/plan` instead.

### Can planning change my files?

During planning, the model is instructed to inspect the code without changing it. The `edit` and `write` tools can write only to the system temporary directory. If you explicitly save a copy of the plan, gfcode writes it to the path you choose.

However, **Bash is not sandboxed**. If you need to keep the original workspace untouched, run Plan in an isolated copy.

### Can I switch models?

Yes. Planning defaults to `all-in-one/best` and execution defaults to `all-in-one/fast`. If the corresponding chain is missing or empty, planning uses your current model and execution uses the model you had selected **before entering plan mode**. Plan checks for configured nodes without testing their connections.

Use `/model` while planning or executing. The footer updates immediately. Starting with the next request, revisions or follow-ups in that stage use your selection. Starting execution or returning to planning applies the new stage’s defaults. When you exit plan mode or finish the plan, normal chat uses the last model you selected manually.

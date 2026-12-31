# Code Review

[中文](README_ZH.md)

Review is built into gfcode. Use it to check what you’re about to commit or review a branch before merging.

## Check your next commit

Enter this in `gf pi`:

```text
/review --staged
```

Review checks only the changes you’ve staged with `git add`. If it finds issues, you’ll see a numbered report. Press `Enter` to open the fix menu:

- **Do not fix, finish review:** keep the report and finish this review without applying fixes.
- **Pick specific findings:** choose the custom option and enter `1,3,5-7` to select items 1, 3, 5, 6, and 7.
- **Choose by severity:** fix `CRITICAL` or `HIGH` findings, both `CRITICAL` and `HIGH`, or all findings.

The default selection follows severity: `CRITICAL + HIGH` when both are present, the available high-priority group when only `CRITICAL` or only `HIGH` is present, and the no-fix option when only `MEDIUM` and `INFO` are found. Press `Esc` (`Esc back`) to return to the report reader without aborting the task. Reports and menus wait indefinitely for your input.

To print the report in your terminal without opening the interactive interface, run:

```bash
gf pi --review --staged
```

## Choose what to review

| What you want to check                                 | Enter in `gf pi`            |
| ------------------------------------------------------ | --------------------------- |
| All branch and working tree changes relative to `main` | `/review`                   |
| Changes relative to another branch, such as `develop`  | `/review --ref develop`     |
| All uncommitted changes, staged and unstaged           | `/review --ref HEAD`        |
| Staged changes only                                    | `/review --staged`          |
| The last 3 commits plus uncommitted changes            | `/review --ref HEAD~3`      |
| Specific files                                         | `/review src/a.ts src/b.py` |

In your terminal, replace `/review` with `gf pi --review`. For example, `gf pi --review --ref HEAD` checks uncommitted changes.

**What’s the difference between reviewing changes and reviewing files?**

- Without file paths, Review reports only issues introduced by the changes. The default scope matches `git diff main` and excludes untracked files. If there’s no diff, Review tells you and skips the model request.
- When you name files, Review checks the files themselves and may flag pre-existing issues. It ignores `--ref` in this case.

## Fix issues and review again automatically

Add `--auto` to let Review handle high-priority findings. For example, to review changes relative to `main` and automatically fix issues:

```text
/review --auto
```

> **Automatic fixes modify your working tree and may create Git commits.** If you want to approve fixes first, use `/review` without `--auto`.

Review automatically fixes only `CRITICAL` and `HIGH` findings. It reports `MEDIUM` and `INFO` findings without fixing them. For each fix, Review asks the model to confirm the issue, verify the change, and commit it separately.

After each round of fixes, Review checks the same scope again until no high-priority findings remain. After **5 fix rounds**, it runs one final review and reports any remaining issues. Errors or a manual abort stop the process early.

**Changed your mind?** In `gf pi`, enter `/review` to choose fixes manually or `/review --auto` to switch to automatic fixes. If fixes are already underway, the switch takes effect next round. It won’t undo changes already made.

## Common questions

### Can reading a report change my files?

Review doesn’t apply fixes during the review step. The `write` and `edit` tools can’t modify your original workspace and are disabled entirely on Windows during review. For builds or tests that write files, Review asks the model to work in a temporary copy.

However, **Bash is not sandboxed**. If you need to keep the original workspace untouched, run the review in an isolated copy.

### Can I switch models?

Yes. In `gf pi`, reviews use `all-in-one/best` when configured and nonempty. Otherwise, they use your current model. Automatic fixes default to the model you were using before the review. The terminal command `gf pi --review` uses your current model.

Use `/model` during an interactive review to switch models for subsequent reviews and fixes. When the command ends or you abort it, gfcode restores your original model.

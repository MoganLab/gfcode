# (gfcode app interactive completion-edit)

- `completion-edit-plan` — 从上下文和未装饰的候选值生成单行替换计划，保持右侧文字。
- `apply-completion-edit!` — 用 Goldfish `editor-replace-range!` 原子应用计划。最低已验证的 Goldfish 修订为 `b045280c7`；原版 18.11.72 不支持，不回退为整框重写。

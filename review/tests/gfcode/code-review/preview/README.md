# (gfcode code-review preview)

- `pi-review-preview` — 通过宿主 Preview、Select 和 Editor 选择待修复问题。报告预览不可取消（Esc/Ctrl+C 被忽略），Enter 进入「选择如何处理审阅结果」菜单。
- 菜单顺序与默认项：同时存在 `CRITICAL` 和 `HIGH` 时依次为「修复 Critical + High」「不修复，结束审阅」「修复 Critical」；只有 `CRITICAL` 或只有 `HIGH` 时第一项为对应高优修复、第二项为「不修复，结束审阅」；只有 `MEDIUM`/`INFO` 时「不修复，结束审阅」排第一。其后固定为「修复所有问题」「自定义修复」「切换到 /review --auto 自动修复高优问题」（按非空项保留）。
- 「不修复，结束审阅」返回 `#f` 并直接结束，不重新打开报告预览，也不发送修复消息或创建 Fix Todo；在菜单中按 Esc（`ui 'select` 返回 `#f`）回到报告阅读器，自定义输入框按 Esc 回到选择菜单。
- 选择菜单向 `ui` 传递 `(ui 'select title options '((escape-hint . "Esc back") (escape-no-abort . #t) (timeout . #f)))`，显示 `Esc back` 提示，Esc 返回 `#f` 但不触发全局 abort；预览和菜单持续等待用户输入，不因默认超时失效。`preview`、`select`、`editor` 共用 arity 兼容适配器：仅当回调可接受第 4 个参数（或变参）时传入 options，兼容旧版固定 `(ui key title value)` 三参数回调。
- 无问题或报告解析失败时按 Enter 同样打开菜单，选项为「结束审阅」（返回 `#f`）与「重新审阅」（返回 `rerun-review`，由交互层/worker 按原始 `/review` 参数重新执行）。
- 自定义编号支持 `1,3,5-7`，重复编号按预览顺序去重。选中「切换到 /review --auto 自动修复高优问题」时返回 `(auto)`，由交互层映射为高优自动选择并发送修复提示词。

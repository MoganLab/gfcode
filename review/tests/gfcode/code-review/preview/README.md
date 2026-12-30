# (gfcode code-review preview)

- `pi-review-preview` — 通过宿主 Preview、Select 和 Editor 选择待修复问题。报告预览不可取消（Esc/Ctrl+C 被忽略），Enter 进入「选择如何处理审阅结果」菜单。
- 菜单顺序与默认项：同时存在 `CRITICAL` 和 `HIGH` 时依次为「修复 Critical + High」「不修复，结束审阅」「修复 Critical」；只有 `CRITICAL` 或只有 `HIGH` 时第一项为对应高优修复、第二项为「不修复，结束审阅」；只有 `MEDIUM`/`INFO` 时「不修复，结束审阅」排第一。其后固定为「修复所有问题」「自定义修复」「切换到 /review --auto 自动修复高优问题」（按非空项保留）。
- 「不修复，结束审阅」返回 `#f` 并直接结束，不重新打开报告预览，也不发送修复消息或创建 Fix Todo；选择菜单本身被取消（`ui 'select` 返回 `#f`）时才回到报告预览重试。
- 选择菜单向 `ui` 传递 `(ui 'select title options '((escape . #f)))`，隐藏 `Esc cancel` 提示并忽略菜单内 Esc，不触发全局 abort；其他选择器不受影响。
- 自定义编号支持 `1,3,5-7`，重复编号按预览顺序去重。选中「切换到 /review --auto 自动修复高优问题」时返回 `(auto)`，由交互层映射为高优自动选择并发送修复提示词。

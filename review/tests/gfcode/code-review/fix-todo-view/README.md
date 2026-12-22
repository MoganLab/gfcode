# (gfcode code-review fix-todo-view)

`(gfcode code-review fix-todo-view)` 负责将 `review-fix-state` 渲染为紧凑 Todo、`todos-snapshot` 完整清单快照、`🔧 Fix n/total` Status 与结算摘要，并提供清理操作。

## 接口

- `review-fix-todo-compact-lines state width`：复用 `todo-compact-lines` 渲染紧凑清单，保留原编号并自动折叠长列表。
- `review-fix-todo-snapshot state`：返回 `todos-snapshot` 所需的 alist 列表，保留完整描述、严重程度和位置。
- `review-fix-todo-status-text state`：返回 `🔧 Fix n/total`，只统计 `done`（`FIXED`）。
- `review-fix-todo-summary state`：返回包含 `fixed`、`skipped`、`failed`、`unconfirmed` 数量的摘要文本。
- `review-fix-todo-render! ctx state`：通过 `ctx` 的 `ui` 过程发布 `review-fix` Widget（`aboveEditor`）、`todos-snapshot` Widget 和 `review-fix` Status；无 `ui` 时不发送事件。
- `review-fix-todo-clear! ctx`：清除上述 Widget、快照和 Status，幂等且不发送摘要。

## 边界

本模块是无会话状态的纯展示与 UI 适配层，不注册事件、不解析消息、不调用 `send-user-message!`，也不覆盖 `review-mode` Status。生命周期由后续 `fix-todo.scm` 管理。

```bash
gf test review/tests/gfcode/code-review/fix-todo-view/
gf doc gfcode/code-review/fix-todo-view
```

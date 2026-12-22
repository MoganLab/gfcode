# (gfcode code-review fix-todo)

手动 `/review` 修复批次的会话生命周期适配。内部复用 `fix-state.scm` 的不可变状态模型与 `fix-todo-view.scm` 的展示层，按 `extension-context` 隔离状态。

## 接口

- `review-fix-todo op ctx data`：按操作执行会话级 Fix Todo 生命周期。
  - `ctx`：`extension-context`，通过其 `ui` 或 `notify` 发送 UI 与摘要。
  - `session_start`：重置该上下文的活动批次并清除展示，返回 `#t`。
  - `start`：`data` 为 `(原编号 . finding)` 非空列表时创建新批次、发布 Widget、快照与 Status；空列表返回 `#f`。
  - `turn_end`：仅从 payload `(message . msg)` 且 `role = "assistant"` 的可见文本块解析 FIX 标记并刷新展示；不同 `turn` 编号只更新内部轮次记录。
  - `agent_end`：从 `messages` 中最后一条 assistant 正文补应用进度，将未明确项结算为 `unconfirmed`（若中止原因则为 `aborted`），发送一次摘要并清理 UI。
  - `abort`：中止结算未确认项、发送一次摘要并清理。
  - `clear` / `review_fix_clear`：不发送摘要，直接清除当前上下文的活动批次与 UI。

## 边界

- 无活动批次时 `turn_end`、`agent_end`、`abort`、`clear` 均无副作用并返回 `#f`。
- 会话之间状态互不污染；`session_start` 不清理其他上下文的 UI。
- 思考块、工具调用、工具结果、user 消息、历史消息和自然语言不触发更新。
- 已结算批次的迟到事件不重复发送摘要。
- 本模块不发送修复提示词，也不负责 `/review` 的 `start` 调用时机（由 `interactive.scm` 在后续 PR 接入）。

```bash
gf test review/tests/gfcode/code-review/fix-todo/
gf doc gfcode/code-review/fix-todo
```

# (gfcode app interactive app-highlight) 模块函数索引

- `%pi-app-pump-highlight!`：向展示 worker 非阻塞提交当前版本的请求，队列已满时留到下次轮询。
- `%pi-app-handle-highlight!`：按轮次、调用编号与版本匹配结果，只更新对应的卡片。

## 按需巡检与待提交标记

巡检由 `<app-diff-run>` 上的 `highlight-dirty?` 标记驱动，不再每轮遍历当前轮工具卡片：

- 标记表示**可能存在尚未成功提交的高亮请求**，不表示 worker 尚未完成高亮。请求提交成功后即通过 `%highlight-requested` 记录版本，worker 尚未返回结果或结果已完成时均不再触发巡检。
- 当前轮没有活动 diff run，或 dirty 为 `#f` 时，`%pi-app-pump-highlight!` 直接返回，不访问工具卡片列表；展示通道已关闭时同样直接返回。
- 只有有效 diff 产生文本高亮（卡片处于 `'pending` 且存在 live highlight view）时才设置 dirty。只有增删行统计、工具失败、非 `write`/`edit` 工具或重复已忽略的 diff 不设置标记。
- 已消费的 diff 若因重复 `tool_execution_end` 从失败恢复为成功、重新具备提交条件，重新设置 dirty；仅恢复标记，不重复应用 diff 或递增版本。
- 巡检中只有完整遍历当前轮卡片列表后才清除 dirty。中途 `chan-try-send!` 因通道已满失败时立即停止本轮扫描并保留 dirty，下轮继续提交剩余未投递任务；已成功投递的任务由版本去重保证不会重复发送。
- `agent_settled` 不清除 dirty，结算后迟到的高亮请求仍可继续投递。
- `run_started` 新建 run 时 dirty 初始化为 `#f`；`%pi-app-reset-diff!` 与历史重建随旧 run 一起丢弃 dirty，新轮次复用 call ID 不会提交旧轮次残留请求。

```bash
gf test app/tests/gfcode/app/interactive/app-highlight
```

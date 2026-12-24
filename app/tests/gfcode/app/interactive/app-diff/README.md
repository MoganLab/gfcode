# (gfcode app interactive app-diff) 模块函数索引

本模块管理 TUI 当前轮的 diff 展示状态。通过 `(import (gfcode app interactive app-diff))` 在应用层接入；它不读写会话文件。

- `%pi-app-handle-diff-event!`：关联运行编号和工具调用编号，记录早到结果。
- `%pi-app-apply-diff!`：工具完成后原地更新匹配的卡片。
- `%pi-app-settle-diff!` / `%pi-app-reset-diff!`：结算时展示汇总，或在新一轮派发时丢弃旧状态。
- `%pi-app-highlight-dirty?`：查询当前轮是否存在可能尚未成功提交的高亮请求；无活动轮次时返回 `#f`。
- `%pi-app-clear-highlight-dirty!`：清除当前轮的高亮待提交标记；无活动轮次时安全忽略。
- `%pi-app-highlight-submit-view`：返回工具卡片当前可提交高亮请求的 live highlight view（存在、状态为 `pending` 且 `requested` 不等于 `revision`），否则返回 `#f`；dirty 标记判定与 `%pi-app-pump-highlight!` 投递共用此资格判断。

## 高亮待提交标记生命周期

标记保存在 `<app-diff-run>` 的 `highlight-dirty?` 字段中，不占用 `<pi-app>` 应用级字段，语义是“可能存在尚未成功提交的请求”而非“worker 尚未完成高亮任务”：

| 事件                                                             | 标记变化                        |
| ---------------------------------------------------------------- | ------------------------------- |
| `run_started` 新建轮次                                           | 初始化为 `#f`                   |
| 有效文本 diff 成功应用并产生 pending highlight view              | 设置为 `#t`                     |
| 只有增删行统计、失败工具、非支持工具的 diff                      | 保持不变（`#f`）                |
| diff 已消费但卡片因重复完成事件恢复成功且存在未提交 pending 请求 | 重新设置为 `#t`                 |
| `%pi-app-pump-highlight!` 完整扫描结束                           | 清除为 `#f`                     |
| 展示通道已满或已关闭导致未能完成提交                             | 保留 `#t`（通道关闭时不再投递） |
| 高亮结果返回、`agent_settled`                                    | 不修改                          |
| `%pi-app-reset-diff!`、历史重建成功                              | 随旧 run 一起丢弃               |

`app-diff-test.scm` 覆盖事件顺序和渲染，`diff-history-test.scm` 覆盖会话恢复隔离（含历史重建丢弃未提交高亮标记），`%pi-app-highlight-dirty-p-test.scm` 与 `%pi-app-clear-highlight-dirty-bang-test.scm` 覆盖标记查询与清除接口。

```bash
gf test app/tests/gfcode/app/interactive/app-diff
```

## 补充说明（源码注释迁移）

- Dispatch retires the old live index even if the optional run marker
- is dropped by a saturated event channel.
- Only internal events reach this boundary; ignore malformed payloads
- rather than letting optional display work interrupt the event loop.
- Agent events are ordered on their channel. A reused call ID
- in a live run must not resolve to an earlier/history card.

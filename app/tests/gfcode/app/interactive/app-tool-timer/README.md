# (gfcode app interactive app-tool-timer) 模块函数索引

`(gfcode app interactive app-tool-timer)` 提供运行中 bash 工具卡片 `Elapsed` 计时器的节拍推进与重绘调度逻辑。

使用时导入：

```scheme
(import (gfcode app interactive app-tool-timer))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 运行中 bash 计数

计时器节拍通过 `<pi-app>` 上的运行中 bash 计数字段（`%pi-app-tool-pending-bash-count`）判断是否需要重绘，避免在没有 bash 运行时每 10ms 遍历全部工具卡片与聊天历史。

- 工具 `tool_execution_start` 新建 pending bash 卡片时注册并递增计数，完成时由卡片 `on-complete` 回调注销并递减；重复 `start`、重复 `end` 或非 bash 工具不会使计数重复累加或降为负数。收到缺失 `start` 的 `end` 时，补建卡片即刻完成，不会扣减其他运行中 bash 的计数。
- `run_started`、`%pi-app-reset-diff!` 与历史重建后调用 `%pi-app-tool-pending-bash-sync!` 按当前活跃工具索引重算计数；同步时仅存在于 `chat` 的遗留 pending 卡片标记为孤儿，不再驱动计时器。`agent_settled` 与 `error` 结算时先通过 `%pi-app-tool-finish-pending-bash!` 将本轮未完成的 bash 卡片标记为中断错误（保留已有输出），触发完成回调注销计数，再同步归零，避免缺失 `tool_execution_end` 时 Elapsed 继续刷新；已完成的工具卡片保留，迟到 diff 结果仍可应用。
- 非事件路径兼容：`pi-app-add-tool-result!` 或直接 `container-add!` 加入的 pending bash 卡片，由计时器按 1000ms 间隔的低频校验（`%pi-app-tool-pending-bash-audit!`）发现后纳入跟踪；`tool-card-set-complete!` 完成已跟踪卡片时通过回调即时注销，不留下过期计数。因此这些路径同样保留自动刷新 Elapsed 的行为。
- `pi-app-tool-timer-tick!` 在计数为 0 时直接返回 `#f`（按需复位 `last-tick`），计数非零时按原 1000ms 节拍触发整帧重绘。
- 查询接口 `pi-app-has-pending-bash-tool?` 保持原有语义不变，仍直接扫描工具索引与聊天容器，兼容非标准路径直接放入 `chat` 的卡片。

## 函数分类索引

详见当前目录下的单元测试用例。

# (gfcode app interactive diff-worker) 模块函数索引

本模块在独立的 go 会话中处理 TUI 展示任务。通过 `(import (gfcode app interactive diff-worker))` 接入。

- `%pi-display-worker`：消费有界快照，从内存计算单卡结果和本轮净变化，不读取磁盘。
- `%diff-job!` / `%diff-finish-turn`：处理单个任务，结算后尝试发送汇总。

测试覆盖净变化、无效输入、预算降级和延迟放行 worker 时的队列调度。

```bash
gf test app/tests/liii/pi/app/interactive/diff-worker
```

## 补充说明（源码注释迁移）

- All procedures reached by go must be visible in its separate session.
- Sixteen slots cap retained baseline/after strings at 8 MiB.
- A slot with #f after is permanently invalid; do not start a new
- baseline after a successful write with no usable snapshot.
- Only derived display data is affected by a computation fault.
- Optional results cannot wait for room in the UI event channel.
- FIFO jobs and a serial producer: the previous
- control is available by the first job of a new run.

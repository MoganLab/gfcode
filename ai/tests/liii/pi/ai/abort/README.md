# (liii pi ai abort) 模块函数索引

`(liii pi ai abort)` 提供 AI 请求与 Agent 工作流共用的会话级中止信号管理，支持绑定通道、检查中止状态和复位。

使用时导入：

```scheme
(import (liii pi ai abort))
```

## 函数索引

- `pi-abort-arm-chan!` - 绑定中止信号通道并排空残留信号
- `pi-aborted?` - 非阻塞检查是否已收到中止信号
- `pi-abort-reset!` - 解除通道绑定并复位中止状态

## 设计说明

- 会话级中止信号注册点（参考上游 pi 的 `AbortController` / `signal` 语义）：TUI 主线程按 ESC 后向 `abort-chan` 发送 `'abort` 信号；worker 会话在流式回调、turn 边界、工具边界等检查点调用 `pi-aborted?` 探测。
- 信号经 `chan` 跨线程传递，检查逻辑与一次性标志缓存在本会话内（`*abort-chan*`、`*aborted?*` 会话级参数/变量），与 `set-pi-retry-logger!` 同属会话级注入模式，不污染其他会话。`*abort-chan*` 为 `#f` 表示未 arm，这是安全默认值（永不中止）。
- 一次性缓存：`pi-aborted?` 非阻塞拉取（`chan-try-recv!`）通道中的 abort 信号，首次取到信号即置位 `*aborted?*` 缓存；之后所有检查点直接命中缓存恒返回 `#t`，保证信号被消费一次后所有后续检查点仍能一致观察到中止状态。
- `pi-abort-wait seconds`：用于重试退避等可中止等待 —— 已置位 `*aborted?*` 时直接立即返回；未 arm 时普通 `sleep`；已 arm 时阻塞 `chan-recv!`（超时毫秒数为 `ceil(seconds * 1000)`）等待中止通道唤醒 worker，因此重试等待期间无需忙轮询，ESC 信号可即时唤醒。
- `pi-abort-arm-chan! ch (drain? #t)`：worker 每次从 `jobs-chan` 取出新任务后调用，先排空 chan 中上一轮任务的残留信号（默认开启，循环 `chan-try-recv!` 直到取尽）并复位 `*aborted?*` 标志，防止上一轮迟到的 abort 误伤新任务。`pi-abort-reset!` 复位为未 arm 状态（测试与无中止场景的安全默认）。

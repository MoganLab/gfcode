# (liii pi ai interruptible-http)

`pi-stream-post` 保留提供方的流式回调，在当前轮次绑定中止通道时用独立 HTTP 进程持有连接。取消时关闭连接并回收进程。非交互调用沿用同步 HTTP。

## 设计说明

- 只有交互式请求需要独立可取消的 socket 连接：本模块把单次 HTTP/SSE 传输放到可独立中止的执行通道中运行。
- 职责边界：provider 的流解码器（decoder）、事件回调（callbacks）、重试策略和会话状态仍全部保留在调用方（主 worker）进程中执行，不随 HTTP 子任务迁移或复制，从而保证事件顺序与状态一致性，同时让用户中止（ESC）能真正中断底层的阻塞 socket 读取。

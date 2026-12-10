# (liii pi ai interruptible-http)

`pi-stream-post` 保留提供方的流式回调，在当前轮次绑定中止通道时用独立 HTTP 进程持有连接。取消时关闭连接并回收进程。非交互调用沿用同步 HTTP。

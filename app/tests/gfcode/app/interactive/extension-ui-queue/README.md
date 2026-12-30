# (gfcode app interactive extension-ui-queue)

扩展交互请求的 FIFO 队列，避免前台选择器或预览占用时丢弃后续请求。

- `extension-ui-queue-add!` 将请求追加到队列末尾，不立即安装。
- `extension-ui-queue-install!` 在前台无选择器时直接安装，视图激活时挂起视图后安装，其余情况入队等待。
- `extension-ui-queue-drain!` 在前台选择器空闲时按 FIFO 顺序安装等待请求。
- `extension-ui-queue-dismiss!` 清空队列并向等待请求发送指定结果，默认 `#f`。退出时传入 `extension-ui-shutdown-dismiss`，避免把关闭误判为 Esc。

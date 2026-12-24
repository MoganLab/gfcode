# (liii pi ai api openai-responses stream)

- [`responses-request-stream`](responses-request-stream-test.scm)：验证流式请求向兼容端点发送与会话标识一致的缓存键和请求头。

## 设计说明

- 流式 SSE 事件（`response.output_text.delta` 等）经 `stream-parse` 映射为内部事件并写入 blocks；重试 / key 轮换 / 空闲超时 / 用户中止骨架复用 `openai-completions` stream 的设计（保留已收到部分内容并以 `"aborted"` 结算、空闲期 progress 探测等）；终态事件（`response.completed` / `incomplete` / `failed` / `error`）后停止解析。
- 日志安全：`%log-id` 只收录限长（≤128 字符）且仅含字母数字 `_ - . /` 的标识符，非字符串记为 `-`，超长或以 `sk-` 开头的值记为 `"[redacted]"`；服务端的自由文本可能包含用户内容或认证信息，不直接写入日志。
- 重放保护：一旦已输出内容或已收到工具调用（即使请求层没有提供事件回调 `on-event`），也不允许重试重放该请求，避免在客户端重复投递已展示的部分内容或工具调用（`emitted?` 检查覆盖 `pending-tools?`、非空 `blocks` 及已派发事件）。

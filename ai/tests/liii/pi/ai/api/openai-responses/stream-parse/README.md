# (liii pi ai api openai-responses stream-parse)

- [`make-responses-stream-decoder`](make-responses-stream-decoder-test.scm)：解析 SSE 分块，终态后忽略后续帧。
- [`process-responses-chunk`](process-responses-chunk-test.scm)：分派事件并更新流状态。
- [`append-responses-stream-text`](append-responses-stream-text-test.scm)：合并正文增量。
- [`process-responses-tool-call-delta`](process-responses-tool-call-delta-test.scm)：按索引累积工具参数。
- [`finish-responses-stream`](finish-responses-stream-test.scm)：结束流，失败时丢弃待处理工具。
- [`extract-responses-stream-error-message`](extract-responses-stream-error-message-test.scm)：读取错误说明。

## 设计说明

- 错误处理：`%fail!` 将失败详情写入现有 `errorMessage`；重试与日志单独使用结构化字段（`code` 取自 `response.error.code` → `error.code` → 顶层 `code`，`kind` 取自 `type`），不能从自由文本猜测错误码。收尾前记下是否有尚未提交的工具。
- 工具调用累积：工具调用按 `output_index` 在 `stream-state` 的 `tools` 中累积，只有流正常结束（`finish-responses-stream`）后才提交为 toolCall 块；失败收尾时丢弃尚未提交的工具。
- 终态帧处理：`make-responses-stream-decoder` 内部用 `terminated?` 标志，收到终态事件后立即收尾，之后不再消费附加帧（包括 `payload_truncated` 和 `[DONE]`）。

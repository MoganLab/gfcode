# (liii pi ai api openai-responses stream-parse)

- [`make-responses-stream-decoder`](make-responses-stream-decoder-test.scm)：解析 SSE 分块，终态后忽略后续帧。
- [`process-responses-chunk`](process-responses-chunk-test.scm)：分派事件并更新流状态。
- [`append-responses-stream-text`](append-responses-stream-text-test.scm)：合并正文增量。
- [`process-responses-tool-call-delta`](process-responses-tool-call-delta-test.scm)：按索引累积工具参数。
- [`finish-responses-stream`](finish-responses-stream-test.scm)：结束流，失败时丢弃待处理工具。
- [`extract-responses-stream-error-message`](extract-responses-stream-error-message-test.scm)：读取错误说明。

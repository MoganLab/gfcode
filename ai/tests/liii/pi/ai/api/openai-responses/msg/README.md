# `(liii pi ai api openai-responses msg)`

将会话转换为 Responses 输入并组装请求体。

- [`responses-build-messages`](responses-build-messages-test.scm)：将会话消息转换为 input 向量。
- [`responses-cache-optimization`](responses-cache-optimization-test.scm)：回归：跨轮追加时缓存前缀保持稳定。
- [`responses-clamp-prompt-cache-key`](responses-clamp-prompt-cache-key-test.scm)：最多保留前 64 个字符；#f 原样返回。
- [`responses-resolve-prompt-cache-key`](responses-resolve-prompt-cache-key-test.scm)：对所有端点采用会话 ID（最多 64 字符），底层未传 ID 时省略。
- [`responses-build-request-body`](responses-build-request-body-test.scm)：返回请求体；仅正整数限额对应 max\_output\_tokens 字段。
- [`responses-build-tool-declarations`](responses-build-tool-declarations-test.scm)：返回按输入顺序排列的扁平 function 声明，保留参数 schema。

```bash
gf test ai/tests/liii/pi/ai/api/openai-responses/msg
```

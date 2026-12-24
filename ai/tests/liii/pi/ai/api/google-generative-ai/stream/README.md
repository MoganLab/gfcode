# (liii pi ai api google-generative-ai stream) 模块函数索引

`(liii pi ai api google-generative-ai stream)` 负责 Gemini 流式请求发起与流程管理：
拼装请求体、发起 SSE 流式请求，并在流式生命周期中处理重试、API key 轮换、
空闲超时与用户中止。

端点构造由 `(liii pi ai api google-generative-ai request)` 提供，
SSE 解析由 `(liii pi ai api google-generative-ai stream-parse)` 提供，
结果结算由 `(liii pi ai api google-generative-ai stream-result)` 提供。

使用时导入：

```scheme
(import (liii pi ai api google-generative-ai stream))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc gemini-request-stream
```

或者指定库名：

```bash
gf doc liii/pi/ai/api/google-generative-ai/stream "gemini-request-stream"
```

## 函数分类索引

### 流式请求
- `gemini-request-stream` - 向 Gemini generateContent 流式端点发起请求，并返回内部 assistant 消息

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/ai/api/google-generative-ai/stream/
```

## 测试文件索引

- `gemini-request-stream-test.scm` — `gemini-request-stream`：SSE 流式请求、thinking 块、错误重试与 key 轮换

## 设计说明

- 用户中止与空闲探测：与 `openai-completions` / `anthropic-messages` 的流式实现一致 —— chunk 回调检测 `pi-aborted?` 时调用 `on-abort` 并返回 `#f` 令 C 层中止 HTTP 下载；libcurl 空闲期 `progress` 回调（≤1s 节拍）探测到中止时返回 `#f`（`CURLE_ABORTED_BY_CALLBACK`）并置位本地 `aborted?`；流尾再补探测一次 `pi-aborted?` 覆盖单 chunk 交付时信号无后续检查点的场景。命中中止时优先走 `%finalize-aborted-stream`（保留已收到部分内容、`stop-reason` 强制为 `"aborted"`），不进入 key 轮换或重试。
- 异常落盘完整性：
  - 非 200、空闲超时以及 HTTP 200 但 `finishReason` 映射为 `error`（如 `SAFETY`）的请求都会连同原始响应落盘（`%log-http-error` 单独抽成过程是为了避免调用点 `cond` 嵌套过深触发 `max-tree-depth` 检查）。HTTP 200 但内容级失败若没落盘会在日志里毫无痕迹，事后无法排障。
  - 重试用尽后的错误结果（`%retry-exhausted-result`）：额度耗尽时优先展示服务商官方消息，否则用状态码与响应体拼错误描述。
- HTTP 200 但 `finishReason = MALFORMED_RESPONSE` 属于可重发错误：服务端生成中途偶发内部校验失败，重发通常即恢复（受 provider 重试上限约束）；重试请求为空 body 但状态 200 时也会带上状态码信息。

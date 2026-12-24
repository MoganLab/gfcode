# (liii pi ai api openai-completions stream) 模块函数索引

`(liii pi ai api openai-completions stream)` 负责 OpenAI Chat Completions API 的
流式请求：构造请求端点、发起 SSE 流式请求，并在流式生命周期中处理自动重试、
API key 轮换、空闲超时与用户中止。

端点构造由 `(liii pi ai api openai-completions request)` 提供，
SSE 解析与状态维护由 `(liii pi ai api openai-completions stream-parse)`
和 `(liii pi ai api openai-completions stream-state)` 提供。

使用时导入：

```scheme
(import (liii pi ai api openai-completions stream))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc openai-request-stream
```

或者指定库名：

```bash
gf doc liii/pi/ai/api/openai-completions/stream "openai-request-stream"
```

## 函数分类索引

### 流式请求

- `openai-request-stream` - 向 OpenAI Chat Completions API 发起流式请求，并返回内部 assistant 消息
  - 用户中止（ESC）处理与 `anthropic-request-stream` 一致：chunk 回调中 `pi-aborted?` 时调用 `on-abort` 并返回 `#f` 令 C 层中止下载；libcurl 空闲期（≤1s 节拍）`progress` 回调探测到中止时置位本地 `aborted?` 并返回 `#f`（`CURLE_ABORTED_BY_CALLBACK`），结算优先走 aborted 分支不进重试/换 key；流尾额外补探测一次，保证单 chunk 交付场景确定性结算为 aborted，保留已收到的部分 `content` 且 `stop-reason` 为 `"aborted"`。
  - 流式响应的错误正文优先取回调累积的 chunk 内容（`%stream-error-body`），其次取 HTTP 响应体；非 200 / 空闲超时的异常请求连同原始响应落盘。
  - 额度耗尽（5 小时/周额度）属于账户级限额，换 key 也无济于事，直接给出可读提示（`pi-usage-limit-error?` 分支），不再重试或轮换 key。
  - OAuth 401 强制刷新（设计文档 1404）：收到 401 且启用 `refresh-oauth-key` 且本次请求尚未刷新过时，强制刷新并重试一次（仅一次）；refresh 失败（401/403/`invalid_grant`）凭据已清除，走 401 报错提示重新 `/login`。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/ai/api/openai-completions/stream/
```

## 测试文件索引

- `openai-request-stream-test.scm` — `openai-request-stream`：SSE 流式请求、工具调用与用量更新
- `openai-request-stream-abort-test.scm` — `openai-request-stream`：用户中止（abort/ESC）端到端集成测试

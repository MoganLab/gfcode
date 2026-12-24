# (liii pi ai api anthropic-messages stream) 模块函数索引

`(liii pi ai api anthropic-messages stream)` 负责 Anthropic Messages API 的流式请求：
拼装请求体、发起 SSE 流式请求，并把流式事件解析为内部 assistant 消息。
请求体拼装与端点构造由 `(liii pi ai api anthropic-messages request)` 提供，
流式事件解析与状态维护分别由 `(liii pi ai api anthropic-messages stream-parse)`
和 `(liii pi ai api anthropic-messages stream-state)` 提供。

使用时导入：

```scheme
(import (liii pi ai api anthropic-messages stream))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc anthropic-request-stream
```

或者指定库名：

```bash
gf doc liii/pi/ai/api/anthropic-messages/stream "anthropic-request-stream"
```

## 函数分类索引

### 流式请求

- `anthropic-request-stream` - 向 Anthropic Messages API 发起流式请求，并将响应转换为内部 assistant 消息
  - 用户中止（ESC）：chunk 回调检测到 `pi-aborted?` 时先调用 `on-abort` 再返回 `#f`，令 C 层中止 HTTP 下载；结算保留已收到的部分内容，`stop-reason` 强制为 `"aborted"`。
  - 空闲期中止探测：libcurl 无数据时也按节拍（≤1s）调用 `progress`，探测到用户中止即返回 `#f` 令 libcurl 中止传输（`CURLE_ABORTED_BY_CALLBACK`）；同时置位本地 `aborted?` 标志，结算时优先走 aborted 分支，不进重试/换 key。
  - 流尾补探测一次中止信号：单 chunk 交付时 `on-event` 发出的 abort 可能没有后续 chunk 检查点，流结束处的补探测保证确定性结算为 aborted。
  - 非 200 / 空闲超时的异常请求连同原始响应落盘，便于事后排障。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/ai/api/anthropic-messages/stream/
```

## 测试文件索引

- `anthropic-request-stream-test.scm` — `anthropic-request-stream`：SSE 流式请求、thinking 块、错误响应与重试

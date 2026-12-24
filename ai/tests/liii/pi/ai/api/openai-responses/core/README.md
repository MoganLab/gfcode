# (liii pi ai api openai-responses core) 模块函数索引

`(liii pi ai api openai-responses core)` 负责 OpenAI Responses API 中
与具体端点无关的核心转换：状态映射、usage 映射、响应解析和可重试错误判定。

使用时导入：

```scheme
(import (liii pi ai api openai-responses core))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc responses-parse-response
```

## 函数分类索引

### 响应字段映射
- `responses-map-stop-reason` - 将 Responses 状态映射到 pi agent 标准 stopReason
- `responses-map-usage` - 将 Responses usage 对象映射为标准 usage alist

### 响应解析与重试判定
- `responses-parse-response` - 将 Responses JSON 响应解析为内部 assistant message
- `responses-is-retriable-error?` - 判断失败是否属于可重试错误

## 运行测试

```bash
gf test ai/tests/liii/pi/ai/api/openai-responses/core/
```

## 测试文件索引

- `responses-parse-response-test.scm` — `responses-map-stop-reason`、`responses-map-usage`、`responses-parse-response`：字段映射、文本、工具调用、错误响应解析及 HTTP 错误详情展示。

## 设计说明

- 内部 `%val` 兼容字符串键与符号键的 alist 取值。
- `responses-map-stop-reason`：`completed` → `"stop"`、`incomplete` → `"length"`、`cancelled` → `"stop"`、`failed` → `"error"`、`toolUse`（含 `function_call` 场景）→ `"toolUse"`，其余字符串/未知值 → `"error"`。
- `responses-map-usage`：Responses 的 `input_tokens` 已含缓存读写，内部按互斥分项累计计费，故 `input` 记为 `max(0, input_tokens - cacheRead - cacheWrite)`；`reasoning`（`output_tokens_details.reasoning_tokens`）属于 `output_tokens` 子集，不额外计入 `totalTokens`。
- 内容块提取：`%extract-message-text` 提取 `message` 类型 output item 的 `content` 内 `output_text` 文本；`%extract-blocks` 按 `output` 数组出现顺序提取文本块、工具调用块与 reasoning 内容。
- `responses-is-retriable-error?`：与 `openai-completions` 一致，额度耗尽（`pi-usage-limit-error?`）不可重试返回 `#f`；状态码 ∈ {0, 408, 409, 429, 500, 502, 503, 504, 529} 可重试，其余不可重试。

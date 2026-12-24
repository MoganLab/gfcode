# (liii pi ai api openai-tool-arguments)

[`openai-parse-tool-arguments`](openai-parse-tool-arguments-test.scm) 解析 Completions 和 Responses 的工具参数。流式响应先合并参数分片，再调用此函数。空串和纯空白生成 JSON 空对象，损坏的 JSON 沿用空列表回退。

## 说明

- `openai-parse-tool-arguments` 只在参数流完整结束后调用：底层 `string->json` 对空白输入返回 EOF 对象而不抛异常，此函数显式将其映射为 `'(())`（`string->json "{}"` 产出的空 JSON 对象内部表示）；非法 JSON 捕获后回退为 `'()`；入参已是 pair 时原样保留。

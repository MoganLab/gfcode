# (liii pi ai api openai-tool-arguments)

[`openai-parse-tool-arguments`](openai-parse-tool-arguments-test.scm) 解析 Completions 和 Responses 的工具参数。流式响应先合并参数分片，再调用此函数。空串和纯空白生成 JSON 空对象，损坏的 JSON 沿用空列表回退。

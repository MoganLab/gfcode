# (liii pi ai api openai-completions msg) 模块函数索引

`(liii pi ai api openai-completions msg)` 负责 OpenAI 协议请求体与消息转换：
将内部会话历史转为 OpenAI messages 向量、把工具定义转换为 function calling
格式，并拼装完整的请求体 alist。

使用时导入：

```scheme
(import (liii pi ai api openai-completions msg))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc openai-build-messages
```

或者指定库名：

```bash
gf doc liii/pi/ai/api/openai-completions/msg "openai-build-messages"
```

## 函数分类索引

### 请求消息与工具

- `openai-build-tool-declarations` - 将内部 tool-definition records 转换为 OpenAI function calling 格式
- `openai-build-messages` - 将内部消息历史转换为 OpenAI Chat Completions messages
  - ESC abort 后可能残留空 content 且无 tool\_calls 的 assistant 消息（`stopReason=aborted`），部分 API 会拒绝，返回 `#f` 跳过（对齐上游 `blocks` 为空时 `continue`，允许产生连续 user 消息）。
- `openai-build-request-body` - 组装 OpenAI Chat Completions 请求体 alist
  - `prompt_cache_key`：最大长度 64（对齐上游 `OPENAI_PROMPT_CACHE_KEY_MAX_LENGTH`），仅向 OpenAI 官方端点注入（`openai-resolve-prompt-cache-key`），第三方兼容端点对未知字段可能报错。
  - 流式请求自动附带 `"stream_options" '(("include_usage" . #t))`：OpenAI / DashScope 兼容端点缺省不在流末 chunk 携带 usage，不声明会导致上下文占比/费用统计全零。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/ai/api/openai-completions/msg/
```

## 测试文件索引

- `openai-build-tool-declarations-test.scm` — `openai-build-tool-declarations`：工具声明格式转换
- `openai-build-messages-test.scm` — `openai-build-messages`：消息角色映射与边界过滤
- `openai-build-request-body-test.scm` — `openai-build-request-body`：请求体组装

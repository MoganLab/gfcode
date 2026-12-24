# (liii pi ai api anthropic-messages thinking) 模块函数索引

`(liii pi ai api anthropic-messages thinking)` 负责 Anthropic 协议的思考（thinking）支持：
把思考级别映射为 token 预算或 effort 档位、向请求体注入 thinking 配置，并在流式解析过程中
维护 thinking 块的开始、增量与结束。

流状态由 `(liii pi ai api anthropic-messages stream-state)` 提供。

使用时导入：

```scheme
(import (liii pi ai api anthropic-messages thinking))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc anthropic-inject-thinking
```

或者指定库名：

```bash
gf doc liii/pi/ai/api/anthropic-messages/thinking "anthropic-inject-thinking"
```

## 函数分类索引

### 思考级别与请求体

- `anthropic-thinking-level->budget` - 将 Anthropic 思考级别映射为对应的 thinking 预算 token 数
  - `minimal`→1024、`low`→2048、`medium`→8192、`high`/`xhigh`/`max`→16384，其余（如 `off`）返回 `#f`。
- `anthropic-thinking-level->effort` - 将思考级别映射为自适应思考的 output\_config.effort 档位
  - 支持 `low`/`medium`/`high`/`xhigh`/`max` 映射为同名 effort 字符串；`off` 或未知级别返回 `#f`。
- `anthropic-adaptive-thinking-model?` - 判断模型是否使用自适应思考（Claude 4.6 起）
  - Claude 4.6 起（Fable / Mythos 全系，Opus / Sonnet 4.6+，Haiku 5+）改用自适应思考：`thinking.type = "adaptive"` + `output_config.effort`；这些模型对 `{"type": "enabled", "budget_tokens": N}` 返回 HTTP 400。未声明其他格式的非自适应模型仍走 `budget_tokens`。
  - `%claude-version` 解析模型 id 返回 `(family major minor)`（允许 `anthropic/claude-...` 前缀）：如 `"claude-opus-5-5"` → `("opus" 5 5)`、`"claude-haiku-4-5-20251001"` → `("haiku" 4 5)`、`"claude-fable-5"` → `("fable" 5 0)`；旧命名（如 `"claude-3-7-sonnet"`，第二段不是 opus/sonnet/haiku/fable/mythos 之一）返回 `#f`。
- `anthropic-inject-thinking` - 按思考级别向 Anthropic 请求体注入 thinking 配置
  - 自适应思考时 `display` 显式设为 `"summarized"`，否则新模型默认 `"omitted"`，thinking 块只有签名没有文本，界面上看不到思考过程。
  - `off` 时不发 `thinking` 字段，由模型按默认行为处理（Opus 5.5 等模型无法关闭思考）。
  - 非自适应模型走 `budget_tokens` 时，若 `max_tokens`（缺省视为 8192）`<= budget`，自动上调为 `budget + 4096` 以满足 API 约束。
  - 显式传入 `format` 为 `"output_config.effort"` 时只注入 `output_config` 不加 `thinking` 块（兼容自行声明格式的模型）。

### 流式 thinking 块

- `anthropic-start-thinking-block` - 开始一个新的 Anthropic thinking 块，重置当前 thinking 状态并派发 thinking\_start 事件
- `anthropic-handle-thinking-delta` - 处理 Anthropic thinking 或 signature 增量，并更新当前 thinking 状态
- `anthropic-finish-thinking-block` - 结束当前 Anthropic thinking 块，将累积内容写入消息块列表

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/ai/api/anthropic-messages/thinking/
```

## 测试文件索引

- `anthropic-thinking-level-to-budget-test.scm` — `anthropic-thinking-level->budget`：各思考级别的预算映射
- `anthropic-thinking-level-to-effort-test.scm` — `anthropic-thinking-level->effort`：各思考级别的 effort 映射
- `anthropic-adaptive-thinking-model-p-test.scm` — `anthropic-adaptive-thinking-model?`：按模型 id 识别自适应思考模型
- `anthropic-inject-thinking-test.scm` — `anthropic-inject-thinking`：按目录声明发送 output\_config.effort，覆盖 adaptive 和 budget\_tokens 分支
- `anthropic-start-thinking-block-test.scm` — `anthropic-start-thinking-block`：thinking 状态建立与事件派发
- `anthropic-handle-thinking-delta-test.scm` — `anthropic-handle-thinking-delta`：thinking 与签名增量累积
- `anthropic-finish-thinking-block-test.scm` — `anthropic-finish-thinking-block`：thinking 块落盘与事件派发

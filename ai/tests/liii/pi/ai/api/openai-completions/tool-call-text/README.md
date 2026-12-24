# (liii pi ai api openai-completions tool-call-text) 模块函数索引

`(liii pi ai api openai-completions tool-call-text)` 负责把"模型把工具调用写在正文里"的
输出还原成标准工具调用：支持 XML 标签形式与 JSON 片段形式，供
`(liii pi ai api openai-completions stream-parse)` 在流结束时补齐 toolCall 块。

使用时导入：

```scheme
(import (liii pi ai api openai-completions tool-call-text))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc parse-openai-text-tool-call
```

## 函数分类索引

### 片段截取与解析

- `extract-openai-json-snippet` - 从模型正文里截取可能的 JSON 片段
- `parse-openai-xml-tool-call` - 从模型正文里解析 XML 形式的工具调用
- `parse-openai-text-tool-call` - 从模型正文里解析工具调用（优先 XML，其次 JSON）

### 流结束补齐

- `maybe-extract-openai-text-tool-call!` - 流结束时从正文里补齐内联工具调用

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/ai/api/openai-completions/tool-call-text/
```

## 测试文件索引

- `extract-openai-json-snippet-test.scm` — `extract-openai-json-snippet`：JSON 片段截取
- `parse-openai-xml-tool-call-test.scm` — `parse-openai-xml-tool-call`：XML 形式解析
- `parse-openai-text-tool-call-test.scm` — `parse-openai-text-tool-call`：XML / JSON 统一解析
- `maybe-extract-openai-text-tool-call-bang-test.scm` — `maybe-extract-openai-text-tool-call!`：流结束补齐

## 内部设计说明

- 背景：一些本地模型（Qwen / DeepSeek-Coder 等）不返回结构化 `tool_calls`，而是把调用以 XML 标签或 JSON 片段写进 assistant 文本，本模块负责兜底还原成 `(name . args)` 描述。
- `%dict-ref`（内部）：兼容字符串键与符号键的 alist 取值，语义与 `(liii pi code config user-fs)` 的 `pi-user-dict-ref` 一致；在此本地实现是为了避免 ai 层反向依赖 code 层。
- `extract-openai-json-snippet` 的截取优先级：
  1. 显式 `<tool_call>...</tool_call>` XML 标签包裹的片段（开标签长度常量 `%openai-tool-call-open-len = 11`）；
  2. ```` ```json ```` 代码块 / 通用 ```` ``` ```` 代码块（`%strip-code-fence` 去掉围栏）；
  3. 含 `name` 字段的最短片段（`%extract-named-json` 截取从 `name` 字段起始到最后一个 `}` 的文本）。
  - 安全 JSON 解析失败（非 JSON 或异常）统一返回 `#f`。
- XML 解析：`parse-openai-xml-tool-call` 对 `<tool_call>` 内的内容优先按 JSON（`name` + `arguments`）解析，失败则按 `<function=...>` 配合 `<parameter=...>` 标签形式解析（`%parse-xml-parameters` / `%parse-xml-parameter` 逐个提取 `(name . value)`）。
- 参数规整：`%normalize-tool-args` 把原始参数规整为 alist —— 已是 alist 直接用，JSON 字符串先解析；`bash` 工具的裸字符串参数归一为 `(("command" . ...))`。
- `maybe-extract-openai-text-tool-call!` 在流结束时执行两步兜底：
  1. 文本或思考内容中能解析出工具调用时写入 `toolCall` 块并派发 `toolcall_start` / `toolcall_end` 事件（`%emit-inline-tool-call!`）；
  2. 没有工具调用但仅有思考内容时，把思考内容转成普通文本块（`%promote-reasoning-to-text!`）。

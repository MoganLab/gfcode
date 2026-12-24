# (liii pi code core tools) 模块函数分类索引

内置工具集。

## 查看函数文档

使用以下命令查看函数文档和测试用例：
```bash
bin/gf doc "函数名"
```

## 函数分类索引

### 导出函数

- `PI_DEFAULT_TOOL_NAMES`
- `PI_ALL_TOOL_NAMES`
- `parse-tools-selection`
- `exclude-tools-from-list`
- `get-tool-definition`
- `execute-tool-call`
- `pi-read-schema`
- `pi-execute-read`
- `pi-write-schema`
- `pi-execute-write`
- `pi-edit-schema`
- `pi-execute-edit`
- `pi-bash-schema`
- `pi-execute-bash`
- `pi-ls-schema`
- `pi-execute-ls`
- `pi-find-schema`
- `pi-execute-find`
- `pi-grep-schema`
- `pi-execute-grep`
- `pi-format-size`
- `pi-truncate-line`
- `pi-truncate-head`
- `pi-truncate-tail`
- `PI_DEFAULT_MAX_LINES`
- `PI_DEFAULT_MAX_BYTES`
- `PI_GREP_MAX_LINE_LENGTH`
- `pi-tool-definition`
- `pi-tool-definition?`
- `pi-tool-definition-name`
- `pi-tool-definition-description`
- `pi-tool-definition-parameters`
- `pi-tool-definition-execute`
- `pi-tool-definition-snippet`
- `pi-tool-definition-guidelines`
- `pi-tool-definition->alist`
- `pi-tool-result`
- `pi-tool-result?`
- `pi-tool-result-content`
- `pi-tool-result-is-error`
- `pi-tool-result-isError`
- `pi-tool-result->alist`
- `pi-trunc-result`
- `pi-trunc-result?`
- `pi-trunc-result-content`
- `pi-trunc-result-truncated`
- `pi-trunc-result-truncated?`
- `pi-trunc-result-truncated-by`
- `pi-trunc-result-total-lines`
- `pi-trunc-result-total-bytes`
- `pi-trunc-result-output-lines`
- `pi-trunc-result-output-bytes`
- `pi-trunc-result-first-line-exceeds-limit?`
- `pi-trunc-result-first-line-truncated`
- `pi-trunc-result-last-line-partial?`
- `pi-trunc-result-last-line-truncated`
- `pi-trunc-result->alist`


## 补充说明（源码注释迁移）

- 只引错误格式化小工具，不整库引入 `(liii pi agent tools)`，避免 `agent tools` -> `tools-parallel` -> `code core tools` 的循环依赖。
- 内置默认工具集；扩展工具可通过 `register-tool!` 声明 `:default-active? #t` 并入默认集（见 `config.scm` 的 `resolve-active-tools` 与 registry 的 `extension-registry-default-tool-names`）——核心不写死扩展工具名。
- 与 `config.scm`/`flow.scm` 的回退语义一致：优先取动态作用域注册表（`with-extension-registry`），缺失时回退默认注册表。TUI worker 会话（`(liii go)` 独立 s7 会话）无 `with-extension-registry` 作用域，扩展工具（如 web_search）依赖此回退才能生成工具 schema。
- 扩展工具可能只接受固定个数的参数：先按 arity 判断能不能带 opts。不用 catch 兜底后重跑——那会把工具自身的失败也重跑一遍。扩展工具可返回带 content 块的 alist（如 web_search 的 sources/details 结构化结果）：直接透传，保持 JSON 事件的结构化字段不丢。

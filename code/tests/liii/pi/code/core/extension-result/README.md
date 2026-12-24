# (liii pi code core extension-result) 模块函数索引

扩展命令执行结果的统一 record 类型。导入：

```scheme
(import (liii pi code core extension-result))
```

## 函数分类索引

- `make-review-error` / `review-error?` / `review-error-message` — 错误结果
- `make-review-no-files` / `review-no-files?` / `review-no-files-message` / `review-no-files-notice` — 无文件
- `make-review-ok` / `review-ok?` — 成功结果，接受文本报告或结构化问题列表
- `review-ok-report` / `review-ok-findings` — 文本结果返回报告字符串和 `#f`，结构化结果返回空字符串和问题列表（可为空）
- `review-ok-present` — 可选的展示回调，worker 在隔离窗口结束后调用
- `make-review-retry` / `review-retry?` / `review-retry-prompt` / `review-retry-on-finish` — 降级重试
- `make-review-session-request` / `review-session-request?` 及字段访问器 — 会话请求
- `make-review-auto-request` / `review-auto-request?` 及字段访问器 — 交互自动修复请求（字段含基础参数、修复配置、审查配置、只读隔离窗口和执行过程 `runner`）
- `review-result?` / `review-result-status` — 统一谓词与 tag


## 补充说明（源码注释迁移）

- 会话结算错误：模型请求失败、截断或占位返回值。无可审查文件。审查成功报告。
- 降级重试请求：结构化失败后用新 prompt/on-finish 再跑一次只读 session。会话执行请求：交给通用 worker 驱动一次只读 session。
- 统一谓词：是否为任一 review 结果变体。取结果变体的 status tag（供仍需按 tag 分发的兼容处使用），返回符号：`error` / `no-files` / `ok` / `retry` / `session-request`。

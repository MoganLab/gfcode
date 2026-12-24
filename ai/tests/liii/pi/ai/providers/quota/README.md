# (liii pi ai providers quota) 模块函数索引

`(liii pi ai providers quota)` 提供服务商额度耗尽（quota / usage limit）识别的共享工具与通用数据结构，包括候选错误标识提取、码表匹配以及错误消息提取。

使用时导入：

```scheme
(import (liii pi ai providers quota))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-quota-error-result
```

## 函数分类索引

### 结构与结果判定

- `pi-quota-limit` - 构造配额限制判定结果
- `pi-quota-limit?` - 判断是否为配额限制判定结果
- `pi-quota-error-result` - 通用状态码与码表配额错误匹配判定
  - 默认实现：仅当 `status-code` ∈ {403, 429} 且候选标识命中 `table` 时返回 `<pi-quota-limit>`，否则返回 `#f`。
  - provider 可以不调用本函数而自行实现更复杂的判定（例如别的状态码、别的字段结构、或需要从结构化字段里读取重置时间）。
- `set-pi-quota-error-logger!` - 设置配额解析异常日志记录器
  - 由 `(liii pi ai log)` 初始化时注入 `pi-log-error!`。quota 层不能反向 import log（会形成 `log -> limits -> registry -> 各 provider -> quota` 的循环依赖），故用回调注入；未注入时静默，不影响判定主流程。

### JSON 错误提取与匹配

- `pi-quota-json-fields` - 从错误响应中提取候选标识与消息
  - 返回 `(候选标识列表 . 官方消息)`，非 alist 的解析结果返回 `(() . #f)`。
  - 候选标识按顺序收集：`code`（顶层）、`error.code`、`error.name`、`type`（顶层）、`error.type`，仅保留能转成非空语义的值（string 经 trim、number、symbol）。
    - `{"error":{"code":"1310","message":"..."}}` → 来自 `error.code`（智谱）。
    - `{"code":1310,"msg":"..."}` → 来自顶层 `code`（数字码转字符串）。
    - `{"type":"error","error":{"type":"exceeded_current_quota_error",...}}` → 包含 `error.type`（kimi）。
    - `{"type":"error","error":{"type":"rate_limit_error",...}}` → 顶层 `type` 与 `error.type` 都会进入候选列表，实际按 `table` 命中哪一个决定。
  - 官方消息依次回退：顶层 `message` → 顶层 `msg` → `error.message` → `error.msg` → `error` 本身为字符串时的值（`msg` 仅接受 string）。
- `pi-quota-match-codes` - 候选标识与服务商码表精确匹配
  - 码表为 `((标识 . 额度类型) ...)`，按 `codes` 顺序遍历，首个 `assoc` 命中项返回 `(标识 . 额度类型)`，全部未命中返回 `#f`。
- `pi-quota-error-message` - 安全提取响应体中的错误消息
  - 正常时返回 `error.message`（可能为 `'()` 等其他类型，由调用方用 `string?` 过滤）。
  - 解析失败（非 JSON、畸形结构）时经注入的 logger 记录 `"quota-parse-error tag=... body=..."` 后返回 `'()`；body 片段超过 120 字符时截断并追加 `"..."`，避免畸形大 body 刷屏。provider 的额度判定函数可直接复用，不必各自内联 `catch`。
- `pi-quota-message-trailing-code` - 从错误消息末尾提取数字业务码
  - 形如 `"..."` 尾部以 `(2067)` 收尾时提取 `"2067"`（括号内至少一位数字，非数字括号内容返回 `#f`；非字符串或空串返回 `#f`）。
  - MiniMax 等服务商把业务码附在消息末尾而没有独立的 `code` 字段。数字码是稳定标识，不受文案改写与本地化影响；判定依据是码本身而不是文案。

## 设计说明

本模块只提供可复用的结构化解析工具（候选错误标识提取、码表匹配、结果结构 `<pi-quota-limit>` 与默认实现「状态码 ∈ {403, 429} + 码表命中」）；具体判定由各 provider 模块（`providers/<id>.scm`）注册的 handler 完成。业务标识字段在各服务商并不统一。

- `<pi-quota-limit>` 字段含义：
  - `kind`：额度窗口类型（`"five-hour"`、`"weekly"`、`"quota"`、`"monthly"`、`"model-permission"` 等，由 provider 定义）。
  - `code`：命中的错误标识（如 `"1310"`、`"exceeded_current_quota_error"`）。
  - `message`：服务商官方消息原文（可能为 `#f`）。
- 内部辅助约定：
  - `%val`：JSON 对象取值兼容字符串键与符号键。
  - `%as-code`：业务标识统一转成字符串（服务商有的返回字符串，有的返回数字）；无法识别为 string/number/symbol 时返回 `#f`。

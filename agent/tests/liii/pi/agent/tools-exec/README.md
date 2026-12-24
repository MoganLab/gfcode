# (liii pi agent tools-exec) 模块函数索引

`(liii pi agent tools-exec)` 提供工具调用的执行与落定段：preflight
通过的 ready 条目在此执行工具本身并落定结果事件（`tool_execution_end`
与扩展 `tool_result` / `tool_execution_end` 桥），toolResult 消息的
提交由批次分发层按源顺序统一触发。

内部段函数以 `%` 前缀命名，仅供 `(liii pi agent tools)` 的串行/并行
分发器与 `(liii pi agent tools-parallel)` 的桥接层组合使用，不作为
对外 API。行为验证见本目录 `%settle-ready-outcome-test.scm` 及
`agent/tests/liii/pi/agent/tools/` 下的批次分发与单调用测试。

使用时导入：

```scheme
(import (liii pi agent tools-exec))
```

## 函数分类索引

### 执行段

- `%execute-ready-entry` - 执行 ready 条目（异常转为该调用的错误结果；
  cwd 快照透传给执行器）
  - 执行阶段：只跑工具本身，不发事件；异常转为该调用的错误结果，不中断整批
    （对齐 pi #3084）。返回 `(raw-res . duration-ms)`。
- `%exec-opts` - 组装执行器 opts（timeout / on-update / gfsh / :cwd 快照等）
- `%aborted-outcome` - 中止时未启动调用的错误结果
  - 执行前检测到 abort：不启动工具，落定为中止错误结果。
- `%tool-executor` - 从 config 取工具执行器（由上层注入；缺失时返回占位错误结果）。
- `%make-on-update` - 构造流式 `on-update` 回调
  - 闭包只捕获字符串 id/name 与 alist args，不捕获 call/entry，避免流式回调
    携带大对象。

### 落定与提交段

- `%settle-entry` - 执行完成后发 end 事件；blocked/skipped 复用 preflight 落定
  - 落定阶段：ready 条目执行完成后发 `tool_execution_end`（UI 与扩展），不发
    toolResult 消息；blocked/skipped 已在 preflight 落定，直接复用。
- `%settle-ready-outcome` - ready 条目的落定段（%settle-entry 的 ready 分支，
  供 tools-parallel 的 runner settle 回调复用；非法返回值形状归一化为
  错误结果，见 #259）
  - 落定阶段兜底：畸形 outcome / 结果形状只降级该调用为错误结果，绝不中断
    整批（其余已落定结果必须保留）。
- `%commit-tool-msg` - 按源顺序提交 toolResult 消息（message\_start/end）
  - 提交阶段：整批落定后按源顺序统一发 toolResult 消息。

### 结果归一化

- `%normalize-raw-res` - 归一化执行器返回值（#259）
  - 自定义执行器 / 扩展工具 / 第三方 parallel-runner 可能返回裸字符串、`#f`、
    vector、非 alist 的 pair 等非结果对象形状，包成错误结果使该调用优雅降级，
    而非在落定阶段抛 `type-error` 拖垮整批（已落定结果丢失）。
- `%truthy?` - 收敛 `isError` 为布尔
  - 扩展 / 第三方执行器可能把 `isError` 写成字符串 `"false"` 或符号 `'false`：
    这些值在 Scheme 里是真值，会把成功调用误标为错误。统一收敛为布尔，只有
    `#t` / `"true"` / `'true` 视为错误。
- `%alist-shape?` - 判断 alist 形状
  - s7 的 `assoc` 要求对象是「元素全为 pair 的真列表」：非 alist 的 pair
    （`(1 2)` / `("a" "b")` / 点对）在落定阶段会抛 `type-error` 拖垮整批。

### 条目访问

- `%entry-ref` - 读取 preflight 条目字段
- `%call-id` / `%call-name` - 提取工具调用的 id 与名称
- `%safe-entry-ref` / `%safe-call-field` - 兜底取字段：entry / call 本身畸形时
  也不抛异常。
- `%settle-failed` - 落定失败时构造错误结果
  - 事件为尽力而为：二次失败不再影响本批次。
- `%settle-executed` - ready 条目正常落定
  - 执行结束事件：供 code-review 等扩展追踪成功的 write/edit；与 `tool_result`
    （执行前可拦截）不同，这里携带最终成功/失败状态。

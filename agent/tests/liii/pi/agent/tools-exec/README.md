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
- `%exec-opts` - 组装执行器 opts（timeout / on-update / gfsh / :cwd 快照等）
- `%aborted-outcome` - 中止时未启动调用的错误结果

### 落定与提交段

- `%settle-entry` - 执行完成后发 end 事件；blocked/skipped 复用 preflight 落定
- `%settle-ready-outcome` - ready 条目的落定段（%settle-entry 的 ready 分支，
  供 tools-parallel 的 runner settle 回调复用；非法返回值形状归一化为
  错误结果，见 #259）
- `%commit-tool-msg` - 按源顺序提交 toolResult 消息（message\_start/end）

### 条目访问

- `%entry-ref` - 读取 preflight 条目字段
- `%call-id` / `%call-name` - 提取工具调用的 id 与名称

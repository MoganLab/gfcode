# (liii pi agent tools) 模块函数索引

`(liii pi agent tools)` 提供 Agent 工具调用的执行器、状态流转、扩展拦截以及消息与结果块的提取转换功能。

使用时导入：

```scheme
(import (liii pi agent tools))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-execute-tool-calls
```

## 函数分类索引

### 键值与内容提取
- `pi-agent-assoc-val` - 兼容符号键与字符串键的 alist 安全取值
- `pi-first-block-from-content` - 从消息 content 中安全提取首个数据块
- `pi-extract-tool-result-text` - 从工具执行结果中提取纯文本输出
- `extract-assistant-text` - 从 Assistant 消息中提取并合并所有文本块
- `pi-filter-tool-calls` - 过滤提取 content 中的所有 toolCall 块
- `pi-extract-tool-result-blocks` - 从会话末尾提取指定数量的工具结果消息块

### 消息构造
- `pi-make-tool-result-msg` - 构造单条 toolResult 消息对象

### 工具调用执行
- `pi-execute-one-tool-call` - 执行单个工具调用并返回结果消息
- `pi-execute-one-tool-call-with-status` - 执行单个工具调用并返回结果与终止标志
- `pi-execute-tool-calls` - 批量执行工具调用列表并返回结果消息列表
- `pi-execute-tool-calls-with-status` - 批量执行工具调用并返回状态与结果
- `pi-fail-tool-calls-length` - 为超长截断未执行的工具调用批量构造跳过失败结果

## 实现说明

### 单调用生命周期：四段式

单个调用的生命周期拆为四段：preflight（串行）→ 执行 → 落定（end 事件，按
完成顺序）→ 提交（toolResult 消息，按源顺序）。串行与并行分发共用同一套
段函数（执行/落定/提交见 `tools-exec`），保证事件协议一致。

- `%preflight-entry` 构造 preflight 结果记录：`state` 为 `ready` / `blocked` /
  `skipped`；`settled` 为已落定的 `(tool-msg . term?)`（blocked/skipped 在
  preflight 阶段立即落定）；ready 携带扩展改写后的 effective-args。
- `%preflight-one-call` 执行 preflight：按源顺序发 `tool_execution_start`、跑
  扩展 `tool_call` 钩子与 active-tools 检查；拦截/中止立即落定结果，通过者
  进入执行阶段。

### 批次分发

- `pi-batch-sequential?` 判定批次是否整批串行：全局 `tool-execution` 为
  `sequential`，或批次内任一工具定义声明 `execution-mode 'sequential`
  （如 questionnaire）。
- `%run-batch-sequential` 串行分发：preflight → 执行 → 落定 → 提交逐个交替，
  与引入并行前的单 `let loop` 语义一致。
- `%run-batch-parallel` 并行分发：并行执行段由 `tools-parallel` 编排；未注入
  runner 时保留第一阶段的父进程内顺序回退，供不依赖 code 域的 agent 单元
  测试使用。preflight 按源顺序串行；执行中触发 abort 时未启动的调用落定为
  跳过；end 事件按完成顺序即时发出，toolResult 消息整批落定后按源顺序提交。

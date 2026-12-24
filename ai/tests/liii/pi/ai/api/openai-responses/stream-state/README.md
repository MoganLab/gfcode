# (liii pi ai api openai-responses stream-state) 模块函数索引

`(liii pi ai api openai-responses stream-state)` 提供 OpenAI Responses API 流式过程中的可变状态载体，累积已完成的消息块、当前文本、用量、停止原因、错误信息、工具调用表与思考内容，字段布局与 `openai-completions` 的 stream-state 对齐。

使用时导入：

```scheme
(import (liii pi ai api openai-responses stream-state))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc make-responses-stream-state
```

## 函数分类索引

### 状态构造与判定
- `make-responses-stream-state` - 创建 OpenAI Responses 流状态记录（全部字段可选，默认 `blocks='()`、`last-text=#f`、`usage='()`、`stop-reason="stop"`、`error-message=#f`、`tools='()`、`last-reasoning=#f`）
- `responses-stream-state?` - 判断对象是否为 OpenAI Responses 流状态记录

### 消息块、文本与思考
- `responses-stream-state-blocks` / `responses-stream-state-blocks-set!` - 读写已完成的消息块列表
- `responses-stream-state-last-text` / `responses-stream-state-last-text-set!` - 读写当前正在累积的文本
- `responses-stream-state-last-reasoning` / `responses-stream-state-last-reasoning-set!` - 读写当前正在累积的思考内容

### 用量、停止原因与错误
- `responses-stream-state-usage` / `responses-stream-state-usage-set!` - 读写用量 alist
- `responses-stream-state-stop-reason` / `responses-stream-state-stop-reason-set!` - 读写停止原因
- `responses-stream-state-error-message` / `responses-stream-state-error-message-set!` - 读写错误信息

### 工具调用
- `responses-stream-state-tools` / `responses-stream-state-tools-set!` - 读写正在累积的工具调用表（按 `output_index` 累积，流正常结束后才提交为 toolCall 块）

## 运行测试

```bash
gf test ai/tests/liii/pi/ai/api/openai-responses/stream-state/
```

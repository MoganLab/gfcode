# (liii pi agent loop-queue) 模块函数索引

`(liii pi agent loop-queue)` 提供 Agent 主循环中的排队消息轮询与注入机制，支持用户方向引导（steering messages）与任务跟进消息（follow-up messages）在各轮次及自然停止前的检测与派发。

使用时导入：

```scheme
(import (liii pi agent loop-queue))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc %poll-steering
```

## 函数分类索引

### 消息轮询
- `%get-poll-fn` - 从 Agent 配置中提取指定的队列轮询回调过程
  - 从 config 取轮询回调（由上层注入；缺失时返回 `#f`）。契约（对齐上游）：
    不得抛错，无消息时返回空表。
- `%poll-config-messages` - 调用指定的轮询回调并安全获取待处理消息
  - 轮询一次并防御性兜底：回调缺失/抛错/返回非表都视为无消息。
- `%poll-steering` - 轮询配置中的 steering 引导消息队列

### 消息注入与流转
- `%inject-steering` - 将文本列表转为 user 消息追加并触发上屏事件
  - 把排队消息的文本转 user 消息追加到 `msgs` 末尾，并 emit 上屏。
- `%maybe-inject-steering!` - 在请求前尝试轮询并注入 steering 引导消息
  - steering 轮询点 1（每轮请求前）：有消息则注入并返回新列表，否则原样返回。
- `%queue-before-stop` - 在单轮自然停止前检查指定队列并注入消息
  - 单队列自然停止前轮询：有消息则注入并返回新列表，无则返回 `#f`。
- `%natural-stop-continue` - 停止前优先检测 steering，其次检测 follow-up，决定是否继续循环
  - 自然停止前轮询点：steering 优先，其次 follow-up（对齐上游：无工具调用
    且无 steering 时才检查 follow-up）；任一有消息则注入、上报 `turn_start`
    并返回新列表，两者皆空返回 `#f`。

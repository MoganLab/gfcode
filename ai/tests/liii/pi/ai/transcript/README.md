# (liii pi ai transcript) 模块函数索引

`(liii pi ai transcript)` 提供请求前转录规范化（对应上游 pi-ai 的 `api/transform-messages.ts`）：在构建 provider 请求体前统一规范化消息列表，跳过 error/aborted 的 assistant 消息、过滤异构模型的思维链并剥离工具思考签名、为孤儿 toolCall 补合成 toolResult、按需归一化 toolCallId，保证请求前缀跨轮稳定。仅作用于请求构建，不改会话持久化。

跨模型判定与内容块净化由子库 `(liii pi ai transcript cross-model)` 提供：

```scheme
(import (liii pi ai transcript))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-normalize-transcript
```

## 函数分类索引

### 转录规范化

- `pi-normalize-transcript` - 规范化消息列表（error/aborted 过滤、跨模型思维链过滤与签名剥离、孤儿 toolCall 补结果、toolCallId 归一化）
- `pi-transcript-normalize-tool-call-id?` - 当前请求是否需要归一化 toolCall id（仅 Gemini 3+）

### 跨模型判定（子库 `(liii pi ai transcript cross-model)`）

- `pi-transcript-same-model?` - 判定历史助手消息是否与当前请求目标属于同一模型
- `pi-transcript-normalize-block` - 内容块净化：跨模型时丢弃思维链并剥离私有签名

## 设计说明

- 请求前转录规范化（对应上游 pi-ai 的 `api/transform-messages.ts`）：在构建 provider 请求体前统一规范化消息列表，**仅作用于请求构建链路，不改会话持久化数据**。目标是保证请求前缀跨轮稳定，并让孤儿 `toolCall` 不再击穿前缀缓存（因孤立 toolCall 导致的 provider 报错或前缀重排）。
- 两遍处理流程：
  1. 第一遍：丢弃 `error` / `aborted` 状态的 assistant 消息（不完整轮次不进入请求历史）；跨模型转换（过滤 `thinking` 思维链、剥离 `toolCall` 的 `thoughtSignature` 与 `text` 块的私有签名）；按需归一化 `toolCall` 的 `id`；`toolResult` 消息按旧 id → 新 id 的 `id-map` 同步替换 `toolCallId`。
  2. 第二遍：维护待回应的 `pending` toolCall 队列（按出现顺序）与已回应的 `answered` toolCallId 集合，对始终未收到 `toolResult` 回应的「孤儿 toolCall」在适当位置合成占位的 `toolResult` 消息，保证每个 tool\_use 后必有对应 tool\_result（孤儿 toolCall 原本会导致 Anthropic/Gemini 400 并破坏跨轮前缀稳定性）。
- toolCall id 归一化规则（对齐上游 `requiresToolCallId` 中 Gemini 部分）：
  - 仅当目标模型为 Gemini 3+（`gemini-3-*` / `gemini-3.1-*` / `gemini-live-3-*` 等主版本号 ≥ 3）时启用；非 Gemini 3+ 不改写 toolCall id。
  - 归一化规则：非法字符（非 `[a-zA-Z0-9_-]`）替换为 `_`，长度超过 64 字符时截断到前 64 字符；关联的 `toolResult` 经 `id-map` 同步更新保持一致。
- 防御性兼容：消息 `role` 统一转字符串比较；消息与块既支持内部 record 对象也支持 alist；遇到既非 record 也非合法 alist 的畸形条目原样跳过而不抛异常。

# `(liii pi ai api openai-responses msg)`

将会话转换为 Responses 输入并组装请求体。

- [`responses-build-messages`](responses-build-messages-test.scm)：将会话消息转换为 input 向量。
- [`responses-cache-optimization`](responses-cache-optimization-test.scm)：回归：跨轮追加时缓存前缀保持稳定。
- [`responses-clamp-prompt-cache-key`](responses-clamp-prompt-cache-key-test.scm)：最多保留前 64 个字符；#f 原样返回。
- [`responses-resolve-prompt-cache-key`](responses-resolve-prompt-cache-key-test.scm)：对所有端点采用会话 ID（最多 64 字符），底层未传 ID 时省略。
- [`responses-build-request-body`](responses-build-request-body-test.scm)：返回请求体；仅正整数限额对应 max\_output\_tokens 字段。
- [`responses-build-tool-declarations`](responses-build-tool-declarations-test.scm)：返回按输入顺序排列的扁平 function 声明，保留参数 schema。

```bash
gf test ai/tests/liii/pi/ai/api/openai-responses/msg
```

## 设计说明

### 缓存优化（关键设计）

OpenAI 对 GPT-5/6 模型仅按序列化后的 `input` 数组 + `tools` 计算缓存键，顶层 `instructions` 字段不计入缓存前缀（GPT-6.2+ 还会把 `instructions` 排在 `input` 之后，落在命中边界之外）。若把系统提示放进 `instructions`，每次请求都会按未缓存输入价计费、缓存命中率趋近 0（见 OmniRoute PR #1346 的 0% 命中复现）。

因此本模块将系统提示一律构造成 `role="system"` 的消息置于 `input[0]`（`%system-message-item`），纳入可缓存前缀，与会话历史、`tools` 一起构成稳定前缀；每轮只追加新 user 消息，仅尾部变化。空系统提示（空串或全空白）不插入，保持 `input` 仅含会话内容。

### 结构约定

- `input` 是扁平 item 列表：`message` / `function_call` / `function_call_output`。
- 工具声明为扁平结构：`type="function"`，`name` / `description` / `parameters` 在顶层，不用 `function` 子对象包装。
- content part 类型按角色区分：`user` → `input_text`，`assistant` → `output_text`；图片块转为 `input_image`，仅在含图片且模型支持图片输入时使用多模态 content 数组，纯文本保留原有字符串/简单表示。
- assistant 消息拆成一条 `message`（`output_text`）加若干 `function_call` item（`%assistant-block->function-call`）；空 assistant 消息（ESC abort 残留）整体跳过，避免被 API 拒绝。
- `responses-build-messages` 逆序用 `cons` 累积再 `reverse` 拼接 `sys-item`；assistant 的多 item 先 `reverse` 后 `append` 到 `acc`，保证最终 `reverse` 后 item 顺序仍为正向 `[message, function_call...]`。
- `prompt_cache_key`：最大长度 64（对齐上游 Responses 文档约束，`responses-clamp-prompt-cache-key` 截断）；它是把同一会话请求路由到同一缓存实例的提示（非强保证）。`responses-resolve-prompt-cache-key` 对所有 Responses 端点采用同一策略（直接使用会话 ID 截断），保留 `base-url` 参数仅为兼容已有调用签名。
- 请求体携带 `store: #f`：无状态使用，每次请求带完整 `input`，不依赖服务端会话存储；`max_output_tokens` 仅正整数限额时注入。

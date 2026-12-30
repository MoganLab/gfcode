# (liii pi ai api openai-extra-headers)

[`pi-openai-extra-headers`](pi-openai-extra-headers-test.scm) 在每次普通或流式请求前合并配置和 settings 的额外头。供应商模型头由组装完请求头后调用的 [`pi-apply-provider-headers`](../request-headers/pi-apply-provider-headers-test.scm) 处理。Completions 额外传入 URL 和会话 ID，以保留 OpenCode 会话头。

## 说明

- 导出函数 `pi-openai-extra-headers` 合并 `config` 的 `headers`、settings 的 `headers` 与 OpenCode 专属会话头（仅当 `url` 含 `opencode.ai` 或 provider 为 `opencode` / `opencode-go` 时附加 `x-opencode-session`，`session-id` 缺失时生成 uuid4）。
- 内部 `opencode-headers` 需要 `url`：只有 Completions 调用方传入 `url`；Responses 协议的会话头由其自身的 request builder 处理，不从这里注入。

## User-Agent 构造

- 导出函数 [`pi-openai-user-agent`](pi-openai-user-agent-test.scm) 从 `config` 的 `gfcode-version` 键读取版本号，非空字符串时返回 `gfcode/加版本号`；键缺失、非字符串或为空字符串时回退为 `gfcode`，不抛异常。
- 版本号由 app 域在构造请求配置时通过 `pi-version` 解析并用 `pi-cfg-set` 写入，ai 域不反向依赖 app 域。

# (liii pi ai api openai-extra-headers)

[`pi-openai-extra-headers`](pi-openai-extra-headers-test.scm) 在每次普通或流式请求前合并配置和 settings 的额外头。仅对 gfcode-go-cn，用原始模型 ID 生成唯一的百分号编码 `model` 头。Completions 额外传入 URL 和会话 ID，以保留 OpenCode 会话头。

# (liii pi ai api openai-extra-headers)

[`pi-openai-extra-headers`](pi-openai-extra-headers-test.scm) 在每次普通或流式请求前合并配置和 settings 的额外头。供应商模型头由组装完请求头后调用的 [`pi-apply-provider-headers`](../request-headers/pi-apply-provider-headers-test.scm) 处理。Completions 额外传入 URL 和会话 ID，以保留 OpenCode 会话头。

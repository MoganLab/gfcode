# `(liii pi ai api openai-responses request)`

构造 Responses HTTP 请求并处理非流式响应。

- [`responses-request`](responses-request-test.scm)：通过本地 HTTP stub 检查端点响应及最终图文请求。
- [`responses-build-endpoint`](responses-build-endpoint-test.scm)：返回 Responses 请求地址，不重复追加路径。
- [`responses-build-headers`](responses-build-headers-test.scm)：返回请求头列表，自定义头中的 \${API\_KEY} 替换为当前值。
- [`responses-build-proxy-alist`](responses-build-proxy-alist-test.scm)：无代理返回空列表；否则为 HTTP 和 HTTPS 设置同一代理。
- [`responses-build-tool-declarations-from-names`](responses-build-tool-declarations-from-names-test.scm)：返回已解析的工具声明，跳过未找到的名称。

```bash
gf test ai/tests/liii/pi/ai/api/openai-responses/request
```

## 设计说明

- 端点规则（`responses-build-endpoint`）：`base-url` 路径已以 `/responses` 结尾时直接使用；以 `/v1` 结尾时追加 `responses`；其余情况追加 `v1/responses`（与 `openai-completions` 的 endpoint 构造策略一致），自动忽略尾部多余 `/`。
- 鉴权与请求头：`Authorization: Bearer <key>`；默认 `User-Agent` 形如 `gfcode/<版本号>`，由 `responses-build-headers` 读取可选末尾参数 `config` 的 `gfcode-version` 生成（缺省回退为 `gfcode`）。非流式 `responses-request` 与流式 `responses-request-stream` 每次尝试（含重试与密钥轮换）都传入 `config`。自定义 headers 中的 `${API_KEY}` 延迟展开，每次尝试（含密钥轮换）都使用本次生效的 `api-key` 替换；自定义 `user-agent` 仍可大小写不敏感覆盖默认值。
- 重试 / key 轮换 / 额度耗尽判定与 `openai-completions` 一致。

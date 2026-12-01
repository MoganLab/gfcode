# `(liii pi ai api openai-responses request)`

构造 Responses HTTP 请求并处理非流式响应。

- [`responses-request`](responses-request-test.scm)：通过本地 HTTP stub 检查端点响应及最终图文请求。
- [`responses-build-endpoint`](responses-build-endpoint-test.scm)：返回 Responses 请求地址，不重复追加路径。
- [`responses-build-headers`](responses-build-headers-test.scm)：返回请求头列表，自定义头中的 ${API_KEY} 替换为当前值。
- [`responses-build-proxy-alist`](responses-build-proxy-alist-test.scm)：无代理返回空列表；否则为 HTTP 和 HTTPS 设置同一代理。
- [`responses-build-tool-declarations-from-names`](responses-build-tool-declarations-from-names-test.scm)：返回已解析的工具声明，跳过未找到的名称。

```bash
gf test ai/tests/liii/pi/ai/api/openai-responses/request
```

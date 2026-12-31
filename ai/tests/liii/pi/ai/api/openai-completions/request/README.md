# (liii pi ai api openai-completions request) 模块函数索引

`(liii pi ai api openai-completions request)` 负责 OpenAI Chat Completions API 的
非流式请求：构造请求端点与头信息、代理配置、工具声明，以及带退避重试与
API key 轮换的 HTTP 请求。

消息转换与请求体由 `(liii pi ai api openai-completions msg)` 提供，
响应解析与错误判定由 `(liii pi ai api openai-completions core)` 提供。

使用时导入：

```scheme
(import (liii pi ai api openai-completions request))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc openai-request
```

或者指定库名：

```bash
gf doc liii/pi/ai/api/openai-completions/request "openai-request"
```

## 函数分类索引

### 端点与请求头

- `openai-build-endpoint` - 构造发往 OpenAI Chat Completions 端点的完整 URL
- `openai-build-headers` - 构造发往 OpenAI Chat Completions API 的 HTTP 请求头
  - 默认 `User-Agent` 由 `pi-openai-user-agent` 根据可选 `config` 参数的 `gfcode-version` 生成（形如 `gfcode/2026.12.28`）；未传 `config` 或未注入有效版本号时回退为 `gfcode`。
  - 非流式 `openai-request` 与流式 `openai-request-stream` 每次尝试（含重试与密钥轮换）都把当前 `config` 传给 `openai-build-headers`。
- `openai-build-proxy-alist` - 根据代理 URL 构造 HTTP/HTTPS 代理配置表

### 工具声明

- `openai-build-tool-declarations-from-names` - 根据内置工具名列表构建 OpenAI function calling 声明

### 非流式请求

- `openai-request` - OpenAI 兼容协议的非流式请求
  - 每次尝试（含密钥轮换）都重新展开请求头模板中的 `${API_KEY}`，保证使用当次生效的 `api-key`。
  - 非 200 的异常请求连同响应体原文落盘，便于事后排障。
  - OAuth 401 强制刷新（设计文档 1404）：`oauth` 凭据收到 401 后强制刷新重试一次（仅一次，标记 `refreshed-once?` 防循环）。服务端可能在本地 `expires` 到期前就判定 access token 失效并返回 401，此时请求层回退强制 refresh 换取新 token 重试；若 refresh 失败（401/403/`invalid_grant`）凭据已被清除，走 401 报错提示重新 `/login`。
  - 日志脱敏：`%token-tail` 只取 token 末 4 位写入日志（空串/短串安全处理），`%oauth-refresh-result-desc` 描述刷新结果不暴露完整 token；`[oauth-401]` 日志写入 `~/.gf/agent/logs/pi-YYYY-MM-DD.log`。

## 运行测试

```bash
bin/gf test tools/pi/tests/liii/pi/ai/api/openai-completions/request/
```

## 测试文件索引

- `openai-build-endpoint-test.scm` — `openai-build-endpoint`：端点路径拼接
- `openai-build-headers-test.scm` — `openai-build-headers`：请求头构造
- `openai-build-proxy-alist-test.scm` — `openai-build-proxy-alist`：代理配置构造
- `openai-build-tool-declarations-from-names-test.scm` — `openai-build-tool-declarations-from-names`：按名生成工具声明
- `openai-request-test.scm` — `openai-request`：非流式请求与额度耗尽测试
- `openai-request-headers-test.scm` — Vertex OpenAI 兼容认证头的非流式/流式 HTTP 集成

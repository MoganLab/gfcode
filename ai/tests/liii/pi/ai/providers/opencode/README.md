# (liii pi ai providers opencode) 模块函数索引

`(liii pi ai providers opencode)` 提供 OpenCode Go 编程订阅服务商的内置配置定义、模型元数据及额度耗尽错误识别。

使用时导入：

```scheme
(import (liii pi ai providers opencode))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc PI_OPENCODE_QUOTA_ERROR
```

## 函数分类索引

### 服务商配置与模型定义

- `PI_OPENCODE_PROVIDER` - OpenCode 服务商基础配置
  - `api` 为 `"openai-completions"`（OpenAI Chat Completions 兼容），`baseUrl` 为 OpenCode Go 官方订阅端点，`envKeys` 依次尝试 `OPENCODE_API_KEY` / `OPENCODE_GO_API_KEY`。
- `PI_OPENCODE_BUILTIN_MODELS` - OpenCode 内置模型定义列表
  - 内置模型共用同一档位表（`low` / `high` / `max`）。

### 额度错误识别

- `PI_OPENCODE_QUOTA_ERROR` - 识别 OpenCode Go 订阅额度耗尽错误
  - HTTP 403/429 且错误标识（顶层 `code`/`type` 或 `error` 内 `code`/`name`/`type`）命中 `GoUsageLimitError`、`go-limit` 或 `FreeUsageLimitError` 时返回 `kind = "quota"` 的 `<pi-quota-limit>`，否则 `#f`。响应示例：
    ```json
    {"type":"error","error":{"type":"go-limit","message":"Usage limit reached. It will reset in ...","metadata":{"limitName":"5-hour"}}}
    ```

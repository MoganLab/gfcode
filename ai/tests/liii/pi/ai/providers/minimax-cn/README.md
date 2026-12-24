# (liii pi ai providers minimax-cn) 模块函数索引

`(liii pi ai providers minimax-cn)` 提供 MiniMax 国内版服务商的内置配置定义、模型元数据及额度耗尽错误识别。

使用时导入：

```scheme
(import (liii pi ai providers minimax-cn))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc PI_MINIMAX_CN_QUOTA_ERROR
```

## 函数分类索引

### 服务商配置与模型定义

- `PI_MINIMAX_CN_PROVIDER` - MiniMax 国内版服务商基础配置
  - `api` 为协议实现标识（`"anthropic-messages"`，对应 `api/` 目录），`baseUrl` 为默认端点，`envKeys` 为依次尝试的 API key 环境变量（对应上游 pi `providers/<id>.ts` 的角色）。
- `PI_MINIMAX_CN_BUILTIN_MODELS` - MiniMax 国内版模型元数据参考清单（已改为登录同步目录，不再登记为内置目录；同步解码见 `(liii pi ai models remote minimax-cn)`）
  - 该供应商模型共用同一 `thinkingLevelMap`（low/medium/high/xhigh/max）。
  - 注意：minimax-cn 已接入登录同步模型目录（`catalog-kinds api-key`，`GET /anthropic/v1/models`），本清单不再登记进 `PI_PROVIDER_BUILTIN_MODELS`，仅作为本地模型文件（`models/minimax-cn/*.json`）规格字段的参考基准。

### 额度错误识别

- `PI_MINIMAX_CN_QUOTA_ERROR` - 识别 MiniMax 国内版额度耗尽错误
  - HTTP 403/429 且消息尾码 = `2067`（2026-10-31 真实响应，走 Anthropic 兼容协议，错误结构为 `{"type":"error","error":{"type":"rate_limit_error","message":"当前已达到 Token Plan 用量上限。… (2067)"}}`）。
  - 额度耗尽与普通瞬时限流的 `error.type` 同为 `rate_limit_error`，不能用 `type` 区分；稳定判据是消息尾部的业务码。无尾码的普通限流返回 `#f` 让上层继续重试。
  - 命中时返回 `kind` 为 `"five-hour"`、code 为 `"2067"` 的 `<pi-quota-limit>`，否则 `#f`。

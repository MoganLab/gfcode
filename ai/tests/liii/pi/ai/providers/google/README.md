# (liii pi ai providers google) 模块函数索引

`(liii pi ai providers google)` 提供 Google Gemini 服务商的内置配置定义、模型元数据及额度耗尽错误识别。

使用时导入：

```scheme
(import (liii pi ai providers google))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc PI_GOOGLE_QUOTA_ERROR
```

## 函数分类索引

### 服务商配置与模型定义

- `PI_GOOGLE_PROVIDER` - Google 服务商基础配置
  - `api` 为协议实现标识（`"google-generative-ai"`，对应 `api/` 目录），`baseUrl` 为默认端点，`envKeys` 为依次尝试的 API key 环境变量（`GEMINI_API_KEY`，对应上游 pi `providers/<id>.ts` 的角色）。
- `PI_GOOGLE_BUILTIN_MODELS` - Google 内置模型定义列表
  - 内置模型共用同一档位表（`low`/`medium`/`high` 映射到大写 `LOW`/`MEDIUM`/`HIGH`）。

### 额度错误识别

- `PI_GOOGLE_QUOTA_ERROR` - 识别 Google Gemini 额度耗尽错误
  - 只认实测遇到过的形态（2026-10-31 实测 `gemini-3.8-flash`）：HTTP 429 且 `error.message`（忽略大小写）含 `"spending cap"`（月消费上限）时，返回 `kind = "monthly"`、`code = "spending-cap"` 的 `<pi-quota-limit>`。
  - 其余 429（瞬时限流、文案不认识、无法解析）一律返回 `#f` 交回原有重试逻辑。未实测过的错误形态不加入判定，避免误杀瞬时限流。

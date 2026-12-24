# (liii pi ai providers zai-coding-cn) 模块函数索引

`(liii pi ai providers zai-coding-cn)` 提供智谱 Z.AI GLM Coding 服务商的内置配置定义、模型元数据及额度耗尽错误识别。

使用时导入：

```scheme
(import (liii pi ai providers zai-coding-cn))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc PI_ZAI_CODING_CN_QUOTA_ERROR
```

## 函数分类索引

### 服务商配置与模型定义

- `PI_ZAI_CODING_CN_PROVIDER` - Z.AI GLM 服务商基础配置
  - `api` 为协议实现标识（`"openai-completions"`，对应 `api/` 目录），`baseUrl` 为默认端点，`envKeys` 为依次尝试的 API key 环境变量（`ZAI_CODING_CN_API_KEY` / `ZAI_API_KEY` / `GLM_API_KEY` / `ZHIPU_API_KEY`，对应上游 pi `providers/<id>.ts` 的角色）。
- `PI_ZAI_CODING_CN_BUILTIN_MODELS` - Z.AI GLM 内置模型定义列表
  - 内置模型共用同一档位表（`low` / `high` / `max`）。

### 额度错误识别

- `PI_ZAI_CODING_CN_QUOTA_ERROR` - 识别智谱 GLM Coding 额度耗尽错误
  - HTTP 403/429 且 `error.code` ∈ {1308, 1310, 1311}：
    - `1308` → `"five-hour"`（5 小时额度窗口耗尽）
    - `1310` → `"weekly"`（每周/每月额度耗尽）
    - `1311` → `"model-permission"`（当前订阅套餐未开放该模型权限）
  - `1302`（并发槽满）、`1303` / `1305`（短时频率）、`1312`（模型拥堵）不是额度耗尽，返回 `#f` 让上层继续重试。
  - `1311` 与额度耗尽同属「不可重试」：套餐里没有该模型，退避重试再多次也不会成功（2026-11-02 实测 `glm-5.2-highspeed`：429 + 1311，原文「当前订阅套餐暂未开放GLM-5.2-Highspeed权限」）。
  - 命中时返回 `<pi-quota-limit>`（携带 kind / code / 官方消息原文），未命中返回 `#f`。

# (liii pi ai providers kimi-coding) 模块函数索引

`(liii pi ai providers kimi-coding)` 提供 Kimi Coding 服务商的协议配置及额度耗尽错误识别，模型来自同步目录。

使用时导入：

```scheme
(import (liii pi ai providers kimi-coding))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc PI_KIMI_CODING_QUOTA_ERROR
```

## 函数分类索引

### 服务商配置与模型定义

- `PI_KIMI_CODING_PROVIDER` - Kimi Coding 服务商基础配置
  - `oauth` 字段登记订阅 OAuth 登录方式标识（`"kimi-code"`，RFC 8628 设备码流程），供 `/login` 选择器识别。

### 额度错误识别

- `PI_KIMI_CODING_QUOTA_ERROR` - 识别 Kimi Coding 额度耗尽错误
  - HTTP 403/429 时按 `error.type`（经 `pi-quota-json-fields` 候选标识提取）为 `exceeded_current_quota_error` 识别订阅额度耗尽（`kind = "quota"`），普通限流不命中返回 `#f`。

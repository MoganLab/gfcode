# (liii pi ai providers qwen-token-plan-cn) 模块函数索引

`(liii pi ai providers qwen-token-plan-cn)` 提供阿里云百炼 QwenCloud Token Plan 团队订阅（中国区）服务商的协议配置及额度耗尽错误识别，模型来自同步目录。

使用时导入：

```scheme
(import (liii pi ai providers qwen-token-plan-cn))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc PI_QWEN_TOKEN_PLAN_CN_QUOTA_ERROR
```

## 函数分类索引

### 服务商配置与模型定义

- `PI_QWEN_TOKEN_PLAN_CN_PROVIDER` - Qwen Token Plan 团队订阅中国区服务商基础配置
  - `envKeys` 顺序体现团队订阅变量优先（`QWEN_TOKEN_PLAN_TEAM_CN_API_KEY`），回退区域共享变量（`QWEN_TOKEN_PLAN_CN_API_KEY`）。

### 额度错误识别

- `PI_QWEN_TOKEN_PLAN_CN_QUOTA_ERROR` - 识别额度耗尽错误（初版占位，返回 #f）
  - 上游未注册专门的 quota handler（`registry.scm` 的 handler 表中也未登记它），429 仍按可重试处理，因此函数恒返回 `#f`。

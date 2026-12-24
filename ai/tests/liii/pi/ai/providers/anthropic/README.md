# (liii pi ai providers anthropic) 模块函数索引

`(liii pi ai providers anthropic)` 提供 Anthropic 官方 API 的内置配置定义与模型元数据。

使用时导入：

```scheme
(import (liii pi ai providers anthropic))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc PI_ANTHROPIC_PROVIDER
```

## 函数分类索引

### 服务商配置与模型定义

- `PI_ANTHROPIC_PROVIDER` - Anthropic 服务商基础配置
  - Anthropic 官方 Messages API（`x-api-key` 认证）。思考参数按模型选择格式，见 `(liii pi ai api anthropic-messages thinking)`。
- `PI_ANTHROPIC_BUILTIN_MODELS` - Anthropic 内置模型定义列表
  - 当前在售的 Claude 模型（2026-11，以 `GET /v1/models` 为准）：上下文 1M、单次输出上限 128K，均支持图片输入与自适应思考；内置模型共用同一档位表（`low`/`medium`/`high`/`xhigh`/`max`）。

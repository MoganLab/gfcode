# (liii pi ai models meta) 模块函数索引

`(liii pi ai models meta)` 提供模型元数据的查找与动态解析，支持环境变量重载、供应商默认端点规范化以及模型规格 record 构建。

使用时导入：

```scheme
(import (liii pi ai models meta))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-resolve-model-metadata
```

## 函数分类索引

### 元数据解析
- `pi-resolve-model-metadata` - 解析指定模型的规格与端点元数据

## URL 等价与缺省规格兜底

- 内部 `%url=?` 在 URI 层面比较两个 API base URL 是否等价（用于判断本地配置端点是否与 provider 默认端点一致）：
  - 空 path 与 `"/"`、显式默认端口（如 `https:443`）与无端口视为等价（RFC 3986 §6.2.3）；
  - path 尾斜杠不敏感：API base URL 的尾斜杠没有语义，属本模块有意的宽松策略。
- 默认 `maxTokens` 兜底值按 provider 能力设定（all-in-one 65536、anthropic 64000、kimi/deepseek 8192、MiniMax 262144、zai/opencode/qwen 131072、其余 16384）。
  - MiniMax 全系 `max_tokens` 上限为 `262144`：同步模型目录只返回 `id` / `display_name` 等身份字段，规格缺失时必须用不超过服务端上限的兜底值 `262144`，否则请求会触发 HTTP 400 `invalid params ... does not support max tokens > 262144 (2013)`。

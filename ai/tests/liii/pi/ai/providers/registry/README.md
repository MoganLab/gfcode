# (liii pi ai providers registry) 模块函数索引

`(liii pi ai providers registry)` 集中管理所有支持的 AI 服务商（Provider）注册表，包括端点 baseUrl、协议类型（api）、API Key 环境变量及内置模型目录。

使用时导入：

```scheme
(import (liii pi ai providers registry))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-provider-record
```

## 函数分类索引

### 注册表与常量定义

- `PI_PROVIDERS` - 全部内置服务商配置注册表
  - `id -> 配置`（`api` / `baseUrl` / `envKeys` 及可选 `catalog-kinds`、`oauth`、`auth-methods` 等 alist 字段）。
  - `"zai"` 为 `"zai-coding-cn"` 的路由别名，共享同一配置；`"opencode-go"` 同理共享 `"opencode"` 的配置。
  - `deepseek`、 `minimax-cn`、`qwen-token-plan-cn` 在注册项中补充了 `(catalog-kinds api-key)`；`kimi-coding` 补充了 `(catalog-kinds oauth api-key)`；`gfcode-go-cn` 标注 `(auth-methods browser-oauth)` 与 `(catalog-kinds oauth)`。
- `PI_SUPPORTED_PROVIDERS` - 支持的服务商名称列表
  - 实际可用的 provider：`anthropic` 为官方 API；旧的 `glm` 已移除（智谱由 `zai-coding-cn` 覆盖）；需要其它端点时用自定义 provider 配置文件 `models/<id>.json`。
- `PI_PROVIDER_BUILTIN_MODELS` - 内置模型目录关联表
  - 只有不从登录流程同步模型的供应商（all-in-one、anthropic、google、zai-coding-cn、ollama、opencode）才登记在这里，提供内置清单。
- `pi-provider-catalog-kinds` - 返回目录请求允许的凭据类型，未登记时返回空表
  - 与 code 层的同步策略对应，不依赖当前是否已有凭据或模型文件；`pi-provider-catalog?` 据此判断 `catalog-kinds` 非空。
- `pi-provider-catalog?` - 判断供应商是否使用登录同步的模型目录

### 服务商配置查询

- `pi-provider-record` - 获取服务商完整配置
- `pi-provider-api` - 获取服务商请求协议标识
  - 协议实现标识如 `anthropic-messages` / `google-generative-ai` / `openai-completions`；未注册 provider 默认返回 `"google-generative-ai"`。
- `pi-provider-base-url` - 获取服务商默认端点地址
- `pi-provider-env-keys` - 获取服务商 API Key 环境变量列表
- `pi-provider-builtin-models` - 获取服务商内置模型列表
  - `pi-provider-oauth`（未单列条目，导出接口）：provider 登记的订阅 OAuth 登录方式标识（如 `"kimi-code"`）；未登记返回 `#f`，`/login` 选择器据此展示二级选择。
  - `pi-provider-auth-methods`：显式配置了 `auth-methods` 时取其值；否则登记了 `oauth` 时默认 `'(api-key device-code)`，其余为 `'(api-key)`；未注册 provider 返回 `'()`。

### 额度错误处理

- `pi-provider-quota-error-handler` - 获取服务商额度错误处理函数
  - 各 provider 注册的「额度耗尽」识别函数，签名为 `(handler status-code body-str) -> <pi-quota-limit> 或 #f`。
  - 查询时 key 会做 trim 与小写归一（兼容字符串/符号入参）；未注册返回 `#f`。当前注册表包含 zai-coding-cn（含别名 zai）、kimi-coding、minimax-cn、google、opencode（含 opencode-go）。
- `pi-provider-quota-error` - 调用服务商额度错误识别
  - 未注册 handler 或 handler 执行抛出异常（`catch #t` 捕获）时一律返回 `#f`。

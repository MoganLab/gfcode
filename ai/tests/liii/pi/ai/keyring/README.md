# (liii pi ai keyring) 模块函数索引

`(liii pi ai keyring)` 提供通用的 API Key 钩子接口，支持请求前动态选取 API Key（如多 key 轮询、负载均衡）以及在收到 429/403 限流响应时自动触发密钥轮换。

使用时导入：

```scheme
(import (liii pi ai keyring))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-request-api-key
```

## 函数分类索引

### 密钥获取与轮换

- `pi-request-api-key` - 获取本次请求使用的 API 密钥
  - 每次请求开始时取本次使用的 key：优先 `config` 的 `request-key` 过程钩子，其次 `request-oauth-key` 钩子，无钩子时回退 `config` 的 `api-key`（`auth.json` 单 key 路径）。密钥池策略由扩展经 config augmenter 注入，核心不依赖任何具体实现库。
- `pi-key-rotation?` - 检查配置是否支持自动换 key
  - 是否启用 429/403 自动换 key 由扩展是否注入 `rotate-key` 钩子决定。
- `pi-rotate-api-key!` - 触发密钥轮换钩子获取新密钥
  - 429/403 后请求换 key：钩子返回下一可用 key 字符串或 `'exhausted`（池耗尽）；无钩子时返回 `#f`（调用方走既有重试/报错路径）。
  - 可选 `port` 仅在提供时作为第 4 参转发给钩子（兼容 3 参钩子签名 `(config current-key status)`）。

### OAuth 401 强制刷新回退

- `pi-oauth-refresh-enabled?` - 检查配置是否启用 401 后 OAuth 强制刷新
  - 设计文档 1404：由配置是否注入 `refresh-oauth-key` 钩子决定（仅 oauth provider 注入）。
- `pi-refresh-oauth-key!` - 触发 OAuth 强制刷新钩子获取新 access token
  - 设计文档 1404：401 后强制刷新 oauth 凭据。钩子签名 `(lambda (config current-key) ...)`，返回：
    - `string?`：新 access token，调用方用其重试一次；
    - `'unauthorized`：refresh 失败（401/403/`invalid_grant`），凭据已清除，需重新 `/login`；
    - `#f`：非 oauth / 无凭据 / 不适用，调用方按现状 401 报错。
  - 无钩子时返回 `#f`（调用方走既有 401 报错路径）。

# (liii pi ai dispatch) 模块函数索引

`(liii pi ai dispatch)` 提供流式请求的协议路由派发层，根据服务商注册表或配置中的协议声明将请求派发至具体的 provider 流式实现。

使用时导入：

```scheme
(import (liii pi ai dispatch))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-request-provider-stream
gf doc pi-request-provider
```

## 函数分类索引

### 协议派发

- `pi-make-request-config` - 构造标准请求配置关联表，自动推导端点与协议
- `pi-request-provider-stream` - 根据协议类型路由并执行流式请求
- `pi-request-provider` - 根据协议类型路由并执行单次非流式请求

## 设计说明

- `pi-make-request-config`：构造标准请求配置 alist。根据 `provider` / `model-id` / `api-key` 自动推导默认协议（`provider-api`）与默认端点（`base-url`），同时填充 `model-meta`、`tools`、`proxy-url`、`settings` 等下游必需字段，并支持通过关键字参数覆盖默认值。内部做配置规范化补齐下游必需字段，防止缺失键触发 `type-error`。
- `model-meta` 统一为 record（相关背景见 issue #1172 后续收敛）：旧格式 alist（例如从会话 JSON 反序列化载入的 `model-meta`）在规范化阶段转成 `pi-model-metadata` record；缺失时用注册表默认值补齐；传入的 record 保持原样，**不再把 record 降级为 alist**。
- 协议路由（`pi-request-provider` 与 `pi-request-provider-stream`）：按 provider 注册表声明的 `api` 字段把请求路由到对应协议实现（对应上游 pi-ai 中 `provider.api` 的路由职责；agent 层经 `request-fn` 参数引用本函数，自身不依赖具体 provider 库）。
  - 协议选择优先级：优先用 `config` 中已解析的 `provider-api`（支持自定义 provider 在 `models/<id>.json` 中声明协议），缺失时才回退 provider 注册表的默认值。
  - `pi-request-provider`（非流式请求）与流式入口共享同一套协议路由和配置规范化逻辑，直接返回一次完整的 assistant 响应；`opt-retry` 参数可显式禁用自动重试，供轻量探活等场景保持单次请求、快速失败。

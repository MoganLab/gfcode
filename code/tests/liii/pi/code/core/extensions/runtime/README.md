# (liii pi code core extensions runtime)

- `bind-extension-runtime` 将工具集合、分支状态、消息队列与 UI 适配器绑定到指定会话。通过 `extension-context-extra` 取得会话能力；不使用全局可变的工具快照。

模型相关能力：`get-request-model` 获取当前普通 `(provider . model-id)`；`set-request-model!` 设置或清除临时模型覆盖；`set-request-chain!` 是其 all-in-one 链快捷方式。`extension-apply-chain` 在请求前派生临时覆盖，普通模型会重新同步协议、认证、请求头、代理与元数据。

# (liii pi code core extensions runtime)

- `bind-extension-runtime` 将工具集合、分支状态、消息队列与 UI 适配器绑定到指定会话。通过 `extension-context-extra` 取得会话能力；不使用全局可变的工具快照。

模型相关能力：`get-request-model` 获取当前普通 `(provider . model-id)`；`set-request-model!` 设置或清除临时模型覆盖；`set-request-chain!` 是其 all-in-one 链快捷方式。`extension-apply-chain` 在请求前派生临时覆盖，普通模型会重新同步协议、认证、请求头、代理与元数据。


## 补充说明（源码注释迁移）

- worker 在任务间保留已绑定 config，绝不放回全局 registry。
- 已绑定 ctx 里的 add-dirs（缺失视为 `'()`）幂等判定必须把它算进去：否则先以缺省 `'()` 绑定过的调用方（如 TUI worker 预绑定）会让后续带 add-dirs 的重绑静默失效，扩展永远看不到额外工作区。
- 写入闸门：flow 在提前触发扩展 agent_end（abort 路径）期间安装，保证扩展条目不会插到尚未落盘的本回合消息之前。先让闸门把该落盘的回合消息补齐再追加本条目，否则父链会绕过未落盘的消息，恢复回放顺序与内存消息顺序不一致。

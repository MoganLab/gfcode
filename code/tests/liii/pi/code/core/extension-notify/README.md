# (liii pi code core extension-notify)

扩展通知注入点测试：`pi-extension-notify-set!` / `pi-extension-notify-reset!` /
`pi-extension-notify?` / `pi-extension-notify`。


## 补充说明（源码注释迁移）

- 当前 arm 的通知回调；`#f` 表示未 arm（安全默认回退 stderr）。触发通知：已 arm 时回调返回回调结果，否则返回 `#f`（调用方回退 stderr）。

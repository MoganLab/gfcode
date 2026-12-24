# (liii pi code core context-usage usage)

`<pi-context-usage>` 记录类型与访问器测试。


## 补充说明（源码注释迁移）

- 上下文占用 record：百分比 + 窗口容量 + 是否已知。`known?` 为 `#f` 表示压缩后尚无新响应占比未知（对齐上游显示 "?"）。

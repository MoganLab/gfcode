# (gfcode app interactive extension-ui-state)

- `make-extension-ui-state` 以回答通道构造空状态，`extension-ui-state-answers` 返回该通道。
- `extension-ui-state-ref` 按 `kind + title` 查询 Status 或 Widget，缺失返回 `#f`。
- `extension-ui-state-set!` 写入或覆盖值，传 `#f` 删除；同名更新先移除旧项再追加到末尾。
- `extension-ui-state-remove!` 幂等删除指定键。
- `extension-ui-state-values` 按插入顺序返回所有值，供渲染层展开，不暴露内部 alist。

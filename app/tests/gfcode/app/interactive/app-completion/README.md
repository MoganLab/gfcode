# (gfcode app interactive app-completion)

- `completion-update!` — 根据编辑器文本、光标与触发原因更新命令或路径菜单。
- `completion-input!` — 处理菜单按键，确认前校验快照；命令 Enter 执行，文件 Enter 仅写回编辑器。

## 补充说明（源码注释迁移）

- 原子替换会同步调用 on-change；这一次变更只更新边框，不重开菜单。
- 刷新中的菜单仅用于显示，不能用旧候选替换新查询。

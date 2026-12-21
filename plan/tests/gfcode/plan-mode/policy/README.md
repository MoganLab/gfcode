# (gfcode plan-mode policy) 模块函数索引

`(gfcode plan-mode policy)` 负责规划态的写入约束：与 `(gfcode code-review policy)` 对齐，在 planning 态开启 guard 临时叠加层，在默认三层 policy 之上追加“工作区内禁止 edit / write”两条内置规则（`block.edit.inside-workspace` / `block.write.inside-workspace`），离开 planning 态时恢复。叠加层不修改三层配置，也不落盘任何文件。

使用时导入：

```scheme
(import (gfcode plan-mode policy))
```

## 函数分类索引

### 只读叠加层

- `pi-plan-readonly-rule-ids` - 叠加的只读规则 id 列表
- `pi-plan-push-guard-policy!` - 进入 planning 态时叠加只读规则
- `pi-plan-pop-guard-policy!` - 离开 planning 态时恢复叠加层

## 与 guard / review 的关系

叠加层由 `(gfcode guard overlay)` 提供，规则来自 guard 内置规则库 `guard/resources/rules/`，不落盘任何文件，也不改写三层配置。

- 运行时 `/plan` toggle 进入 planning 态时 push，切回 normal/executing 时 pop；
- 从历史快照恢复到 planning 态时（`restore-state` 后）补 push 一次；
- 工作区内的 `edit` / `write` 由 policy 拦截，工作区外被默认 `block.edit.outside-workspace` / `block.write.outside-workspace` 拦截，仅系统临时目录（高优先级 `allow.edit.tmpdir` / `allow.write.tmpdir`）仍可写；
- bash 不再硬拦截，由规划态提示词约束（与 review 一致）。

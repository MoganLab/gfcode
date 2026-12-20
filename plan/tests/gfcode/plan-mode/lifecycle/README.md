# (gfcode plan-mode lifecycle) 模块函数索引

`(gfcode plan-mode lifecycle)` 切换工具集、处理计划预览与选择菜单，并通过宿主启动执行或细化计划的下一轮。

## 函数分类索引

### 会话构造

- `make-plan-session` - 创建规划态会话事件处理过程

生成有效计划或手动 `/plan` 时先只读预览 `plan.md`，阅读后进入决策菜单：执行、仅退出、继续规划或细化。
执行态下 `/plan` 由前台非阻塞回看（不经过本模块）；用户选择暂停后以哨兵参数 `/plan __plan-mode:replan__` 触发重新规划：保留原计划全文与步骤进度，恢复只读工具与 guard 叠加层，发送梳理工作区改动并主动询问的提示。

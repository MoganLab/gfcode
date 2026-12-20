# (gfcode plan-mode state) 模块函数索引

`(gfcode plan-mode state)` 管理规划、执行与待办状态，并沿会话分支恢复进度。

## 函数分类索引

### 状态构造

- `initial-state` - 常规态初始状态
- `toggle-plan` - 在常规态与规划态之间切换
- `accept-plan` - 在规划态记录已确认的计划步骤及全文
- `start-execution` - 将规划态转为执行态
- `pause-execution` - 暂停执行，保留原计划、工具和步骤进度，返回规划态

### 状态查询

- `planning?` - 是否处于规划态
- `executing?` - 是否处于执行态
- `todos` - 读取待办清单
- `saved-tools` - 读取进入规划态前保存的工具
- `saved-model` - 读取进入规划态前的逻辑模型 `(provider . model-id)`，无快照返回 `#f`
- `finished?` - 执行态下是否全部完成
- `todo-lines` - 将待办渲染为带勾选符号的展示行
- `plan-markdown` - 读取规划态保存的完整计划 Markdown 全文

### 进度与持久化

- `mark-progress` - 依据助手输出标记步骤完成
- `snapshot` - 将状态序列化为可持久化数据
- `restore-state` - 从分支条目恢复状态
- `assistant-text` - 从助手消息提取文本内容

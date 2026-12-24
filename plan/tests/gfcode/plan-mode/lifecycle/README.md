# (gfcode plan-mode lifecycle) 模块函数索引

`(gfcode plan-mode lifecycle)` 切换工具集、处理计划预览与选择菜单，并通过宿主启动执行或另存计划的下一轮。

## 函数分类索引

### 会话构造

- `make-plan-session` - 创建规划态会话事件处理过程

生成有效计划或手动 `/plan` 时先只读预览 `plan.md`，阅读后进入决策菜单：执行、仅退出、继续规划或 Save plan.md as: 另存。进入规划时保存当前普通模型；执行优先使用 `all-in-one/fast`，缺失时恢复该快照模型。规划或执行期间确认 `/model` 会清除临时覆盖并固定用户选择，在该阶段内（含自动续轮）持续生效；阶段转换（退出、完成或重新规划）才重置固定。
`gf pi --plan` 进入手动规划态，`gf pi --plan --auto` 与 `/plan --auto` 启用自动模式：进入规划态时不提供 `question` 工具、提示词要求不主动提问，生成有效计划后跳过预览与决策菜单直接执行；不带 `--plan` 时默认普通对话启动。自动模式仅在本次规划生效，阶段转换后失效。`/plan` 只接受 `--auto`、`--quit`、`--do` 独立选项，附加正文或未知参数报错且无副作用；任务需进入规划态后作为独立消息提交。
决策菜单的 Save plan.md as: 经 `ui 'custom "plan-save"` 请求前台另存组件，由用户输入 `.md` 路径后直接写入文件（不走 `write` 工具，不受规划态 guard 写边界限制），保存成功即退出规划态，取消返回菜单。另存只写当前预览版本，不记住路径，后续计划不自动覆盖该文件。
规划态中 `/plan [--auto | --quit | --do]` 切换 plan/autoplan 模式或退出，选项独立使用、附加正文报错：重复当前模式保留已有计划与待办进度；生成期间前台经规划控制通道提交切换与退出，lifecycle 在 `before_agent_start`（每轮请求前）与 `agent_end`（生成结束）前排空应用，`--quit` 丢弃本次生成的计划直接退出，`switch` 按最新模式处理结果，不中断、不自动执行正在生成的回复。
`/plan --do` 手动预览已保存的计划并进入决策菜单（与规划态已有计划时重复 `/plan` 同链路）；无计划时只提示“计划没有生成”，不调用模型、不执行。前台在队列忙碌时不写入控制通道，只 flash 提示等待生成结束。
执行态下 `/plan` 由前台非阻塞回看（不经过本模块）；用户选择暂停后以哨兵参数 `/plan __plan-mode:replan__` 触发重新规划：保留原计划全文、步骤进度与普通模型快照，恢复只读工具与 guard 叠加层，发送梳理工作区改动并主动询问的提示。
从历史快照恢复到 planning 态时补 push 一次只读叠加层，使后续工具调用受 guard 拦截（与运行时 toggle 进入 planning 对齐）。

执行态的可见 Todo 在 `render!` 内由 `(text . completed)` 私有映射为 `make-todo-item`（序号即 `id`，完成映射 `done`、其余 `pending`，无额外元数据），通过 `todo-compact-lines` 以 `aboveEditor` 发布到 `plan-mode` Widget，并同步完整 `todos-snapshot` 供前台 `/todos` 非阻塞回看；不推断 `in-progress`。非执行态清除这两个 Widget。执行提示词、`plan-todo-list`、完成卡、重新规划提示及 `plan-mode-preview` 仍使用 `todo-lines` 原格式。相关测试见 `todo-view-test.scm`。

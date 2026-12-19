# Plan Mode 测试导览

从仓库根运行 `gf test plan/tests/gfcode/plan-mode/`。这组测试不启动 Pi，也不需要凭据。

- `rules/`：工具列表裁剪、计划提取和完成标记。
- `policy/`：planning 态只读叠加层（guard overlay）开关测试。
- `state/`：快照、活动分支与执行边界，含完整计划 Markdown 全文存储与恢复。
- `lifecycle/`：模拟 UI 预览、选择、取消和 Refine 调度；生成计划或手动 /plan 时先预览 plan.md 再决策。
- `questionnaire-test.scm`：宿主工具调用、答案回传及 Execute 续轮。
- `continuation-test.scm`：自动续轮、等待输入、取消、重复事件和无进展。
- `working-test.scm`：虚拟终端中预览后连续执行、一次完成、Stay 保留及 Working 状态。

## /plan 行为

在普通模式输入 `/plan` 进入规划态；在规划态再次输入 `/plan`：

- 已有计划时先只读预览 `plan.md`（完整方案全文，可滚动翻页；预览高度按终端行数自适应，默认半屏，按 Tab 在半屏/全屏两档切换），阅读后按 Enter 进入决策菜单（执行 / 仅退出 / 继续规划 / 细化），Esc 返回对话保留计划；
- 尚无计划时直接退出规划态。

模型自然生成有效计划后同样先预览再决策，与手动 `/plan` 共用同一条链路。计划全文与编号步骤一并存入会话快照，恢复会话后可继续预览与执行。

规划态的只读约束与 code-review 对齐：edit / write 改由 guard 临时叠加层拦截（工作区内禁写），bash 不再硬拦截、由提示词约束。真实客户端回放属于外部插件仓库 `gfcode-plan-mode` 的验收记录，未纳入本仓库。

# Plan Mode 测试导览

从仓库根运行 `gf test plan/tests/gfcode/plan-mode/`。这组测试不启动 Pi，也不需要凭据。

- `rules/`：工具列表裁剪、计划提取和完成标记。
- `policy/`：planning 态只读叠加层（guard overlay）开关测试。
- `state/`：快照、活动分支与执行边界。
- `lifecycle/`：模拟 UI 选择、取消和 Refine 调度。
- `questionnaire-test.scm`：宿主工具调用、答案回传及 Execute 续轮。
- `continuation-test.scm`：自动续轮、等待输入、取消、重复事件和无进展。
- `working-test.scm`：虚拟终端中三步连续执行、一次完成及 Working 状态。

规划态的只读约束与 code-review 对齐：edit / write 改由 guard 临时叠加层拦截（工作区内禁写），bash 不再硬拦截、由提示词约束。真实客户端回放属于外部插件仓库 `gfcode-plan-mode` 的验收记录，未纳入本仓库。

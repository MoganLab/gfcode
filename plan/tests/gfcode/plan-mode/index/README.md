# (gfcode plan-mode index) 模块函数索引

`(gfcode plan-mode index)` 是 plan-mode 扩展入口，注册 `--plan`、`--auto` 标志，`/plan` 与 `/todos` 命令及会话事件钩子。默认不进入规划态；`--plan` 进入手动规划态；`--plan --auto` 进入自动规划态。配置增强器按解析参数设置 flag/auto 传入会话构造。`--auto` 需配合 `--plan` 或 `--review`（`--review --auto` 自动修复审查问题；`--plan` 与 `--review` 互斥）。`/plan` 只接受 `--auto`（切换到自动规划态）、`--quit`（退出规划阶段）、`--do`（手动预览已保存计划并进入决策菜单）三个独立选项，附加正文或未知参数报错且无副作用；任务需进入规划态后作为独立消息提交。计划 Markdown 的另存改由预览后决策菜单的 Save plan.md as: 选项触发，不再提供 `--path` 参数。

## 函数分类索引

### 扩展入口

- `extension` - 扩展工厂，注册标志、命令与事件钩子，返回加载标记；`--auto` 需配合 `--plan` 或 `--review`，违反时抛 `pi-arg-error`

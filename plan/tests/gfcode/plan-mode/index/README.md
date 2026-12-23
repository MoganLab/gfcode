# (gfcode plan-mode index) 模块函数索引

`(gfcode plan-mode index)` 是 plan-mode 扩展入口，注册 `--plan`、`--auto`、`--path` 标志，`/plan` 与 `/todos` 命令及会话事件钩子。默认不进入规划态；`--plan` 进入手动规划态；`--plan --auto` 进入自动规划态。`--path` 必须显式配合 `--plan`，取值必须以 `.md` 结尾，由配置增强器透传到会话构造。配置增强器按解析参数设置 flag/auto，并把 `plan-path` 传给会话构造。`--auto` 需配合 `--plan` 或 `--review`（`--review --auto` 自动修复审查问题；`--plan` 与 `--review` 互斥），`--path` 需配合 `--plan`（validator 校验）。`/plan` 支持 `--auto`（切换到自动规划态）、`--quit`（退出规划阶段）、`--path`（设置输出文件，独立使用）、`--do`（手动预览已保存计划并进入决策菜单）与任务正文；带正文时先进入或切换到目标模式再发送正文。

## 函数分类索引

### 扩展入口

- `extension` - 扩展工厂，注册标志、命令与事件钩子，返回加载标记；`--auto` 需配合 `--plan` 或 `--review`，`--path` 需配合 `--plan` 且取值需 `.md` 后缀，违反时抛 `pi-arg-error`

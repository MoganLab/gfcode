# (gfcode plan-mode index) 模块函数索引

`(gfcode plan-mode index)` 是 plan-mode 扩展入口，注册 `--plan`、`--auto`、`--no-autoplan` 标志，`/plan` 与 `/todos` 命令及会话事件钩子。`--plan` 默认启用自动规划态：配置增强器在 plan 为真且未设 `--no-autoplan` 时置 auto 为真。`--auto`、`--no-autoplan` 仅配合 `--plan` 生效（validator 校验组合与互斥），自动模式经配置增强器传入会话。`/plan` 支持 `--auto`（切换到自动规划态）、`--quit`（退出规划阶段）与任务正文；带正文时先进入或切换到目标模式再发送正文。

## 函数分类索引

### 扩展入口

- `extension` - 扩展工厂，注册标志、命令与事件钩子，返回加载标记；`--auto`、`--no-autoplan` 的 validator 要求其配合 `--plan` 使用且互斥，单独使用或同时使用抛 `pi-arg-error`

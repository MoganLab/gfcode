# (gfcode app interactive plan-control) 模块函数索引

`(gfcode app interactive plan-control)` 提供 Plan 模式状态栏的前台同步辅助：生成期间前台把 `/plan`、`/plan --auto` 的控制指令投递成功后立即记录目标模式并刷新状态栏；后台下发的 `plan-mode` 状态到达时回显同模式或表示阶段转换，保护用户最新选择，避免后台旧状态回退前台刚切换的显示。

## 函数分类索引

- `pi-app-plan-control-switch!` - 控制指令投递成功后记录前台用户模式（`'auto` / `'manual`）并即时写入 plan-mode 状态栏文案，不等待后台事件
- `pi-app-plan-sync-from-backend!` - 接收后台 `plan-mode` 状态：无前台选择时据文案展示；已有选择且回显同模式时保持；相反时不回退（旧事件防回跳）；`#f` 或执行进度（`📋`）文案表示阶段转换，清除前台模式并交还后台文案

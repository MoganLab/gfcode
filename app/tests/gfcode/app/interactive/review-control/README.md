# (gfcode app interactive review-control) 模块函数索引

`(gfcode app interactive review-control)` 提供 Review 模式切换控制通道的前台生命周期辅助：在 Review 任务结算（正常或异常/中止）时清除活动标志并排空控制通道中的残留切换指令，避免影响下一次 Review。

## 函数分类索引

- `pi-app-reset-review-control!` - 将 `review-active?`、前台用户模式与轮次、`review-mode` 状态全部清除，并排空 `pi-app-review-control-chan` 中的剩余消息；重复调用或通道已关闭均不抛异常
- `pi-app-review-control-switch!` - 记录前台用户选择的模式（`'auto` / `'manual`），自动模式初始化为 round 1，并即时同步状态栏（修复期间隐藏）
- `pi-app-review-sync-from-backend!` - 接收后台 `review-mode` 文案：未选择模式时记录，已选择时仅同步轮次，不回退用户选择；`#f` 移除当前展示

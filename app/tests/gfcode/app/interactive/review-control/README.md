# (gfcode app interactive review-control) 模块函数索引

`(gfcode app interactive review-control)` 提供 Review 模式切换控制通道的前台生命周期辅助：在 Review 任务结算（正常或异常/中止）时清除活动标志并排空控制通道中的残留切换指令，避免影响下一次 Review。

## 函数分类索引

- `pi-app-reset-review-control!` - 将 `review-active?` 置为 `#f` 并排空 `pi-app-review-control-chan` 中的剩余消息；重复调用或通道已关闭均不抛异常

# (gfcode app interactive app-plan-review)

执行态 `/plan` 的非阻塞回看与暂停重新规划。

- `pi-app-try-plan-review!` 在执行态、队列忙碌且有缓存的计划快照时接管无参数 `/plan`，由前台直接渲染预览，不派发到 worker；其余情况返回 `#f` 交常规扩展命令路径。
- `pi-app-open-plan-review!` 安装只读预览组件（不可取消，Esc/Ctrl+C 被忽略），阅读后 Enter 进入三选项菜单：返回对话继续执行、暂停执行重新进入规划模式、Save plan.md as: 把计划全文另存到指定 `.md` 文件。菜单 Esc 返回对话不中止后台任务，暂停才中止；另存保存或取消都返回对话，不中断后台执行。预览全屏时隐藏应用页脚与扩展状态栏，与规划态预览行为一致。
- `pi-app-plan-review-pause!` 置位暂停意图并发出中止信号；主循环在 `agent_settled` 后据此提交哨兵参数 `/plan __plan-mode:replan__`，由 plan-mode lifecycle 触发重新规划。

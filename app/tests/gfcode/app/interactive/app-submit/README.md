# (gfcode app interactive app-submit) 模块函数索引

`(gfcode app interactive app-submit)` 提供应用层输入提交流程处理。

使用时导入：

```scheme
(import (gfcode app interactive app-submit))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-app-submit!
gf doc pi-parse-extension-command
```

## 函数分类索引

- `pi-app-submit!` - 提交普通消息或分发交互命令

- `pi-parse-extension-command` - 解析规范 slash command 名及原始参数（ST3 实现）

- `pi-app-try-plan-control!` - 规划态且队列忙碌时把 `/plan`、`/plan --auto`、`/plan --quit` 解析为控制指令写入规划控制通道，不派发 worker；控制指令投递成功后立即把目标模式写入 `plan-mode` 状态栏（`📝 plan` / `📝 plan --auto`），不等待后台事件；`/plan --do` 在忙碌时不写控制通道，只 flash 提示等待生成结束；非规划态或空闲返回 `#f` 交常规路径

- `pi-app-try-review-control!` - Review 活动且队列忙碌时把无参 `/review`、`/review --auto` 解析为 `(switch . #f)`、`(switch . #t)` 写入 Review 控制通道，不派发 worker、不注入消息、不发送中止信号；写入成功后立即把前台选择的模式写入状态栏（手动为 `🔍 review · /review --auto: switch to auto`，自动为 `🔍 review --auto · round N · /review: switch to manual`），并 flash `Switched to manual review.` / `Switched to auto review.`；发送失败时保留原模式、原状态栏与输入内容。非 Review 活动态或带文件/其他参数返回 `#f`

- `pi-app-submit-extension-command!` - 投递 `(extension_command name args (provider model-id))` 任务，第 4 项为提交时刻的界面模型（Review 的 `entry-model`）；`review` 命令投递成功后立即把 `review-active?` 置位，非 Review 或投递失败时不置位；`%submit-command!` 内部返回投递是否成功。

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

## 补充说明（源码注释迁移）

- 规划态状态栏文案以 📝 开头时表示处于规划中（📝 plan / 📝 plan --auto）。
- 执行态文案以 📋 开头（📋 plan --do i/n），此时后端 switch-mode! 不会切换
- 模式，前台不应改写状态栏，故不识别为规划态、不接管 /plan 控制指令。
- 生成期间前台据此识别 /plan、/plan --auto、/plan --quit 并写入规划控制通道。
- 向规划控制通道写入一条控制消息。
- chan-try-send! 返回 #t 成功、#f 表示超时（通道满），在通道已关闭或
- 类型错误时抛 value-error/type-error。任一失败都落盘日志并返回 #f，
- 成功返回 #t。失败绝不静默吞掉。
- 解析 /plan 参数为控制指令：--quit -\> (quit)，--auto -\> (switch . #t)，
- 无 --auto -\> (switch . #f)。/plan 严格只接受上述独立选项，附加正文
- 或未知参数直接报错，不写控制通道、不投递 follow-up、不切换状态栏。
- 返回 #t 表示已接管（含报错接管），#f 表示非规划态，回退常规路径。
- 非法参数：只提示用法，不写控制通道、不投递 follow-up、
- 不切换状态栏，保留编辑器原文
- Review 运行期间把 /review 与 /review --auto 解析为模式切换指令写入
- Review 控制通道，不派发 worker、不作为普通消息注入、不发送中止信号。
- interactive 在当前轮次审查决策点前排空应用，使切换在下一轮生效。
- 仅在 Review 任务活动且队列忙碌时接管；带文件/标志参数或非 review
- 命令不接管，交常规路径。无参 /review -\> (switch . #f)，
- /review --auto -\> (switch . #t)；连续切换以最后一次为准。
- 通道不能序列化过程：只发送命令名，worker 侧从注册表重新解析 handler
- bash 模式边框联动（对齐 pi onChange + updateEditorBorderColor）：
- 文本（去前导空白后）以 ! 开头 → 绿色；否则恢复当前 thinking 级别颜色
- 补全由编辑器行与逻辑光标决定；bash 边框仍按整段输入更新。
- 用户提交：/model 切换模型；/session 展示统计；/name 管理名称；
- /resume 恢复历史会话；! 前缀执行 bash；其余消息按运行状态路由：
- 空闲 → 等待队列（现有调度）；busy → steering（默认，回车）
- 或 follow-up（:mode 'follow-up，alt+enter）注入运行中/下一轮任务
- /skill: 展开与菜单展示共用 enable-skill-commands 门控
- bash 模式：!cmd 直接经 bash 执行（对齐 pi 的 !/!! 前缀行为）；
- 命令为空（仅 "!" 或 "!!"）时回退为普通消息提交（对齐 pi 的 fall-through）
- busy：按模式注入运行中任务（steering / follow-up）
- 发送新消息时把对话记录拉回末尾（恢复 follow），
- 否则用户停留在历史位置会看不到自己的新消息
- 空闲：进入等待队列，沿用现有调度路径

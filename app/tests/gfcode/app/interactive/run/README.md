# (gfcode app interactive run) 模块函数索引

`(gfcode app interactive run)` 提供交互模式事件循环与运行主入口。

使用时导入：

```scheme
(import (gfcode app interactive run))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 弹框内只取当前滚轮事件，紧随的点击等输入仍发给选择框。
- 退出备用屏后把对话记录打印回主屏，
- 对齐上游 fullscreenExitOutput=transcript 的行为。
- 仅标准终端执行：虚拟终端（测试用）没有真实输出端口。
- 历史内容由 pi-app-transcript-lines 提供（完整消息列表，
- 不含页眉横幅与输入区）；任何异常都不得影响退出流程。
- 
- 性能关键：整个输出包裹在同步输出协议（\\x1b\[?2026h / \\x1b\[?2026l）中，
- 并禁用自动换行（\\x1b\[?7l），一次性原子写入终端，避免终端逐行触发滚屏重绘。
- 退出宽限期（毫秒）：中止在途任务后等待其结算的时间上限。
- 上游 pi 退出时直接 process.exit（不等后台任务）；这里给 worker 一个
- 短暂窗口把会话落盘并上屏 Aborted 提示，超时则强制退出。
- 退出前中止在途 agent 任务（对齐上游 pi 的 session.dispose() → agent.abort()）：
- worker 线程此刻正阻塞在 LLM 流式 HTTP 请求上，而进程退出会 join go 线程池
- （GoThreadPool 析构 → shutdown → join 全部 worker 线程），
- 若不主动中止，进程会一直等到 provider 超时（默认 300s）才真正退出，
- 表现为“已退出全屏界面，但终端迟迟不返回提示符”（卡住）。
- 
- 返回 #t：宽限期内已结算，可走常规 exit 路径
- 返回 #f：仍未结算，调用方需强制退出（跳过线程池 join）
- 退出即丢弃排队消息（对齐上游 process.exit 丢弃未发送的消息）：
- 否则宽限期内收到 agent\_settled 解锁队列后，settle! 会调用
- pi-app-drain-queue! 把这些消息再次派发给 worker，
- 等用户已要求退出后又发起新的 LLM 请求
- 与 ESC 相同的中止信号（agent 流式 + 运行中的 ! 命令）
- 宽限期内等待 worker 结算（会话文件落盘 + agent\_settled 事件）
- force-exit：宽限期后仍未结算时的强制退出钩子。
- 默认 emergency-exit（s7 的 \_exit）：跳过 go 线程池 join 与 C++ 静态析构，
- 保证后台请求卡住时终端仍能立即回到 shell 提示符（对齐上游 pi 的 process.exit）。
- 测试可注入空实现以在进程内观察退出路径。
- 分支切换监听：worker 会话回调经 event-chan 发 branch\_changed，
- 由主循环 pi-app-poll-events! 消费并更新 footer；
- 非 git 仓库时为 #f（make-branch-watcher 内部优雅降级）
- 开启 bracketed paste：粘贴内容整体交给编辑器，
- 其中的换行不会被当成 Enter 提交
- 进入备用屏：整屏由 TUI 独占，退出后主屏内容原样恢复
- 开启鼠标事件上报（XTerm 1000/1002/1006）：
- 滚轮用于滚动对话记录
- 前导 import 错误由结果 channel 返回，不能靠 worker 内 catch。
- 优先轮询来自后台 Worker 的事件流上屏；随后检测终端缩放
- 执行回看“暂停”后，原任务停止（agent\_settled 已结算）时提交
- 哨兵参数触发重新规划；此时队列空闲，常规 /plan 派发可用
- /exit 命令请求退出：置位后离开主循环，复用与 Ctrl+D 完全
- 一致的退出清理路径（中止在途任务、退出备用屏、打印会话记录）
- Ctrl+C：若有激活选区则优先复制到剪贴板，不清空输入框；
- 无选区时仅清空输入框，从不退出、也不中断正在跑的任务。
- Ctrl+V：优先尝试读取外部剪贴板图片（图片转临时文件路径并粘贴）；
- 无图片时读取文本，复用编辑器的 bracketed paste 处理
- Ctrl+D：输入框严格为空时退出（EOF 语义）；
- 非空时不再吞掉按键，落到下方通用分支交给编辑器
- 前向删除光标右侧字符（与 Delete 键一致）。
- 同一次按键只执行一种语义：删除后恰好变空也不退出，
- 下一次独立 Ctrl+D 才按 EOF 语义退出。
- /view 阅读器激活时，Esc/q 仅关闭阅读器，不中止后台任务。
- 忙时浮层不能吃掉本轮的中止键；先发中止再通知浮层关闭。
- 但只读预览（扩展预览、/plan 回看）先接管 Esc：交给预览处理，
- 可取消预览自行关闭，不可取消预览忽略 Esc，均不中止后台任务。
- /plan 回看选项菜单激活时 Esc 仅返回对话，不中止后台任务。
- 按 Escape 时（对齐上游 pi 的 onEscape 优先级链）：
- busy：发 abort 信号中断任务（worker 检查点探测后
- 以 aborted 结算）；队列空闲：仅撤回至 editor；
- ! 命令运行中：另发 bash 中止信号（abortBash 语义）
- alt+up：仅撤回排队消息到编辑器，不中止运行中任务
- （对齐上游 app.message.dequeue 键位）
- 按 shift+tab 时：循环切换 thinking level，
- footer 右下角标签与编辑器边框/Working 颜色同步更新
- 按 ctrl+t 时：全局切换思考块显示/隐藏（对齐上游
- app.thinking.toggle），已上屏卡片折叠为单行 Thinking...，
- 状态写入 settings.json 的 hideThinkingBlock 键
- 对话记录滚动：page-up/page-down 整页，
- ctrl+shift+up/down 单行，ctrl+home/ctrl+end 跳到首尾
- （对齐上游 tui.altScreen.top / tui.altScreen.bottom）
- 鼠标事件：滚轮上下滚动对话记录。
- 连续到达的鼠标事件一次取走：滚轮合并为一次滚动、只渲染一帧，
- 避免单事件渲染耗时大于事件到达间隔时输入不断积压（越滚越慢）
- 按 ctrl+o 时：全局切换 bash/工具输出卡片的展开与折叠
- 复制选区：Ctrl+Shift+C；alt-c 来自 Option+C（终端把 Option 配置为 Meta/Esc+ 时）。
- 注意：macOS 的 Command 键由终端拦截，Command+C 不会到达这里，
- 该场景由上方鼠标释放时的 copy-on-select 覆盖。
- 空闲轮询：busy 时推进 Working spinner 动画（内部自带 80ms 节拍）。
- 自适应休眠：busy 保持 10ms 保证流式上屏与动画顺滑；
- 空闲时只等用户按键，睡 50ms（键盘延迟无感，
- 每秒唤醒从 100 次降到 20 次，显著降低空闲 CPU 底噪）
- 退出清理（顺序重要）：
- 1. 先中止在途 agent 任务：worker 线程阻塞在 LLM HTTP 请求上，
- 进程退出会 join go 线程池，不中止就会等到 provider 超时才退出
- 2. 关闭鼠标事件上报（与进入时对称），
- 再离开备用屏（主屏内容自动恢复），
- 最后把对话记录打印回主屏，避免退出后看不到本次会话内容
- 3. 关闭任务通道，后台 worker 收到 eof 后退出，
- 避免进程退出时后台线程仍在阻塞 recv 导致崩溃
- 4. 停止分支监听：C 层 watcher 撤销，后台泵收到 stopped 后自行退出
- 5. 宽限期后仍未结算：强制退出（\_exit，不等 go 线程池 join），
- 对齐上游 pi 退出时 process.exit 的即时返回语义，
- 保证终端不会因后台请求卡住而收不到 shell 提示符

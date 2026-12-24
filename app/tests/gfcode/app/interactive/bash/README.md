# (gfcode app interactive bash) 模块函数索引

`(gfcode app interactive bash)` 提供Bash 子进程卡片与后台执行 Worker。

使用时导入：

```scheme
(import (gfcode app interactive bash))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- % 前缀助手必须导出：go 工作会话只能看到各库导出绑定，
- worker 源码重求值后会引用它们（对齐 pi-bash-send-event! 的导出缘由）
- bash mode 主题色（pi system-theme bashMode: green）
- !! 排除卡片用暗色（对齐 pi colorKey "dim"：结果不进入模型上下文）
- error (#ea7f81 = okhsl(20 72% 67%))
- 折叠态预览行数（对齐 pi BashExecutionComponent PREVIEW\_LINES = 20）
- 卡片状态：running → complete(0) / error(N) / timeout(-1)
- 超宽行截断到终端宽度，保证布局稳定
- 状态区行列表：运行中 / 省略提示 / 退出码，均为带色整行
- 渲染逻辑：
- 边框 / " \$ cmd" 绿粗体 / 空行 / 输出（折叠取尾部 N 行） / 空行 / 状态行 / 边框 / 空行
- 隐藏行数按折叠预览计算（与展开状态无关，对齐 pi hiddenLineCount）
- 输出非空时：空行 + 输出行（对齐 pi 的 "\\n\${output}" 结构）
- 状态区：仅在有输出时前置空行（Running... 直接跟在头部后）
- 点击切换展开（对齐上游）：click + 左键 + 已完成时翻转；
- running 中的卡片不响应
- 设置输出文本（对齐上游 appendOutput + Text 组件：
- 剥 ANSI（CSI+OSC）、\\r\\n→\\n、\\r→\\n（进度条帧变为独立行）、
- TAB 展开为定宽 3 空格；尾部空行不渲染；空串归一化为无行）
- 结束运行：exit-code 0 → complete；-1 → timeout；-2 → aborted（ESC 中止）；其他 → error
- 卡片是否仍在运行（含已派发尚未开始执行的排队命令）：
- ESC 中止 ! 命令的门控（对齐上游 isBashRunning）
- 组件级谓词：chat 容器中的子项是 component，其 data 才是 <bash-card> 状态
- ESC 中止路径：流式执行 + 50ms 轮询点探测，中止时杀进程树返回 -2
- 无中止探测的同步捕获路径
- 生产执行器：返回 (values 清理后合并输出 退出码)；-1 超时、-2 中止
- （:check-abort 走流式探测路径，对齐上游 AbortController/signal）；
- 输出对齐上游 session.executeBash（剥 ANSI/OSC、删控制字符与 \\r）
- 安全带超时的事件发送（导出：go 线程只能看到导出绑定）
- 单个 ! 任务的执行与结算：中止返回 -2 并在已产生输出后追加
- Command aborted（对齐 agent bash 工具的 %format-bash-result）；
- 异常统一回传 bash error 事件
- 后台工作协程：顺序消费 (id command excluded?) 任务，回传
- bash\_complete 事件（主线程据此回填卡片并注入会话上下文）。
- abort-chan 是 ! 命令的 ESC 中止信号通道（对齐上游 abortBash）：
- 任务开始排空残留信号（防旧 abort 误伤新任务，语义对齐
- pi-abort-arm-chan!），执行期间流式轮询点探测即杀树返回 -2。
- 通道关闭（TUI 退出）时 recv 返回 eof-object，循环正常结束；
- go 线程只能看到导出绑定，故此过程必须顶层导出
- 排空上一轮残留的 abort 信号：ESC 在任务间隙到达的信号
- 不应中止下一个任务（对齐上游：abortBash 只中止运行中命令）

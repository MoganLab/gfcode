# (gfcode app interactive app-events) 模块函数索引

`(gfcode app interactive app-events)` 提供应用层异步事件轮询、消费与卡片派发。

使用时导入：

```scheme
(import (gfcode app interactive app-events))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- add-\*! 仅修改容器，由 pi-app-drain-queue! / pi-app-render! 上屏
- 对话变化会使滚动行数缓存失效，下一次统计时重新渲染。
- 扩展状态行（对齐上游 ctx.ui.notify -\> showStatus）：聊天区 dim 提示，不进输入区
- 新建卡片继承 Ctrl+T 当前隐藏状态（对齐上游 hideThinkingBlock 传入构造器）
- Job 携带初始模型选择；运行中切换由 prepare-request 读取。
- 队列调度：消费前先上屏深蓝卡片并即时渲染；返回 #t 表示本次消费并渲染
- bash 完成后按 id 回填卡片；未排除结果经 record-sink 注入会话。
- 分支变化优先读取 git-dir 下的 HEAD，否则按 cwd 探测。
- 新事件：(end id name args is-error? result \[duration-ms\])
- 旧自定义 handler：(end name args is-error? result)
- 记录当前会话路径，供退出统计使用。
- 状态条目落盘失败：仅以警告卡片上屏，不影响已生效的界面状态
- 事件第三项为当前模型上下文窗口，缺省为 #f。
- 缺少窗口时回退至页脚记录值。
- 全零 usage 沿用当前占比，避免异常闪回 "0.0%"。
- 自动压缩后上下文已重建，占比未知（显示 "?"，对齐上游）
- all-in-one 交接后刷新页脚当前节点；普通供应商清空为 #f
- 扩展通知（经 event-chan 投递的状态行）：渲染为聊天区 dim 提示
- worker 消费了 steering / follow-up 注入消息：
- 移除待处理显示并上屏正式用户卡片（对齐上游 message\_start 双动作）
- 重载目录后更新可选模型，登录时同步当前会话的选择。
- aborted 时先显示提示，再解除 busy 锁定。
- Review 任务结束（正常或中止）：清除活动标志与残留切换指令

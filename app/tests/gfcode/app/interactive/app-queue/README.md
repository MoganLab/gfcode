# (gfcode app interactive app-queue) 模块函数索引

`(gfcode app interactive app-queue)` 负责交互式会话的队列注入与撤回：
steering（busy 时回车）与 follow-up（busy 时 alt+enter）消息的通道写入与
显示列表同步，以及 ESC 撤回时的待处理消息回收（对齐上游 pi 的
`queueSteering` / `queueFollowUp` / `restoreQueues`）。

使用时导入：

```scheme
(import (gfcode app interactive app-queue))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

### 注入消息

- `pi-app-queue-steering!` - steering 注入（busy 时回车）：写入通道 + 追加显示列表
- `pi-app-queue-follow-up!` - follow-up 注入（busy 时 alt+enter）：写入通道 + 追加显示列表

### 消费同步与撤回

- `pi-app-remove-pending-message!` - worker 消费注入消息后同步显示列表
- `pi-app-restore-queues!` - ESC 撤回全部排队消息并清空显示列表
- `pi-app-handle-escape!` - 处理 ESC 键：清除选区或发出中止信号、标记 cancelling 并撤回排队消息

## 补充说明（源码注释迁移）

- 安全带超时的通道发送：通道异常（已关闭等）时静默降级，仅保留显示列表
- 列表移除首个等于 text 的元素（对齐上游 indexOf+splice 的消费同步）
- steering 注入（busy 时回车）：写入通道 + 追加显示列表
- follow-up 注入（busy 时 alt+enter）：写入通道 + 追加显示列表
- worker 消费注入消息：优先从 steering 显示移除，其次 follow-up
- （与 worker 侧 steering 优先的消费顺序一致）
- 非阻塞排空通道（ESC 撤回时与显示列表对齐后丢弃残余）
- 通道残余中不在显示列表里的部分（防御性兜底，正常恒为空）
- 撤回全部排队消息（ESC）：steering → follow-up → 等待队列，
- 按上游顺序合并返回；同时排空两个通道并清空显示列表
- ESC 与退出共用的中止信号发射：agent 任务（busy 时）与运行中的 ! 命令；
- bash 通道仅在命令运行时发送，避免陈旧信号误伤下一个命令
- 撤回排队消息到编辑器：排队内容在前、编辑器当前内容在后，\\n\\n 连接
- ESC 键处理：清除选区或中止在途任务并撤回排队消息
- 返回 #t

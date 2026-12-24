# (liii pi agent queue) 模块函数索引

`(liii pi agent queue)` 提供 Agent 交互与调度所需的消息等待队列与待投递注入队列，包含空闲/繁忙状态机与多种消费粒度控制。

使用时导入：

```scheme
(import (liii pi agent queue))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc make-pi-message-queue
```

## 函数分类索引

### 调度消息队列 (<pi-message-queue>)

`<pi-message-queue>` 是消息等待队列与调度状态机：

- `status`: `'idle`（空闲）、`'busy`（有任务正在执行）或 `'cancelling`（正在被 ESC 中止）；
- `items`: 等待被消费的消息队列（内部复用 SRFI-117 `list-queue`，FIFO）。

该类型负责 TUI 主线程的整轮任务调度（idle/busy 状态机）。

- `make-pi-message-queue` - 创建空闲状态的新消息调度队列
- `pi-message-queue?` - 判断是否为消息调度队列对象
- `pi-queue-empty?` - 判断调度队列是否为空
- `pi-queue-length` - 获取调度队列中的排队消息数量
- `pi-queue-idle?` - 判断调度队列是否处于空闲（idle）状态
- `pi-queue-busy?` - 判断调度队列是否处于繁忙（busy）状态
- `pi-queue-cancelling?` - 判断调度队列是否处于正在中止（cancelling）状态
- `pi-queue-items` - 获取调度队列中所有等待消费的消息列表
- `pi-queue-enqueue!` - 追加消息到调度队列尾部
  - 发送消息：无论当前是否 busy/cancelling，都先进入等待队列。
- `pi-queue-dequeue-next!` - 在空闲状态下消费队首消息并转入繁忙态
  - 只有当前是 idle 且队列非空时，才能消费队首消息并转入 busy 状态。
- `pi-queue-finish-task!` - 通知当前任务完成并重置状态为空闲
  - 前序任务完成通知：解除 busy/cancelling 锁定，恢复为 idle。
- `pi-queue-set-busy!` - 标记调度队列为繁忙状态
  - 两个入口：测试模拟 busy 态；以及绕过 `dequeue` 直投 `jobs-chan` 的
    扩展命令提交（`pi-app-submit-extension-command!`）。两条路径的结算均经
    `agent_settled` → `pi-queue-finish-task!` 解除。
- `pi-queue-set-cancelling!` - 标记调度队列为正在中止（cancelling）状态
  - 用户按 ESC 中止任务时调用。
- `pi-queue-restore-all!` - 撤回并排空调度队列中所有未消费消息
  - 快捷键撤回队列：排空所有未被消费的消息并返回。

### 待注入消息队列 (<pi-pending-queue>)

`<pi-pending-queue>` 是 steering / follow-up 待处理队列（对齐上游 pi 的
`PendingMessageQueue`），只表达“运行中/运行后注入消息”的投递粒度，与
`<pi-message-queue>` 的整轮任务调度分工：

- `mode`: `'one-at-a-time`（每轮只投递队首一条，默认）或 `'all`（一次性投递全部）；
- `items`: FIFO 消息队列。

- `make-pi-pending-queue` - 创建待注入消息队列对象（默认单条投递模式）
- `pi-pending-queue?` - 判断是否为待注入消息队列对象
- `pi-pending-mode` - 获取待注入队列当前的投递模式 ('one-at-a-time 或 'all)
- `pi-pending-mode-set!` - 设置待注入队列的投递模式
- `pi-pending-empty?` - 判断待注入队列是否为空
- `pi-pending-length` - 获取待注入队列中消息数量
- `pi-pending-items` - 获取待注入队列中全部排队消息列表
- `pi-pending-enqueue!` - 将消息追加到待注入队列末尾
  - 入队：追加到队尾，返回当前长度。
- `pi-pending-peek` - 预览即将投递的消息（不从队列移除）
  - 预览下次投递将取走的消息，不移除：`one-at-a-time` 只看队首一条，`all` 看全部。
- `pi-pending-drain!` - 消费并移出当前符合投递模式的消息
  - 消费：取走 peek 选中部分并从队列移除。
- `pi-pending-clear!` - 清空并返回全部排队消息（用于撤回）
  - 清空并返回全部剩余消息（ESC 撤回回编辑器用）。

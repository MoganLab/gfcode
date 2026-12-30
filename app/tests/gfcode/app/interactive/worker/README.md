# (gfcode app interactive worker) 模块函数索引

`(gfcode app interactive worker)` 提供交互式模式后台 Worker，负责异步驱动 Agent 会话主循环并投递事件。

使用时导入：

```scheme
(import (gfcode app interactive worker))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 异常出口的扩展清理事件

`pi-tui-run-worker` 的回合异常出口（如 Provider 直接抛错，可能没有正常 `agent_end`）会通过运行期扩展事件桥发送一次 `review_fix_clear`，供 Review 扩展按当前会话清理修复 Todo。

- 不伪造正常 `agent_end`，不改变原有错误日志、`error` 卡片及随后的 `agent_settled #f` 时序。
- 清理事件及其监听器异常不会掩盖原始 Provider 异常。
- 正常完成时不发送 `review_fix_clear`。

## 补充说明（源码注释迁移）

- worker 线程通过重新 import 库并求值 procedure-source 执行，调用链内部函数须全部导出
- 轮询一条注入消息：非阻塞拉取并同步回发事件
- worker 运行期 cfg：注入 steering / follow-up 轮询回调，同名键一律替换
- 覆盖 cfg 的模型相关项（会话内 /model 切换后下一条消息生效，对齐上游 setModel）。
- 1404：委派 worker-model 的共享实现，含 oauth 401 刷新钩子重同步。
- /compact 仅作用于 worker 当前绑定的会话。压缩成功后通知主线程重建
- 可见历史，失败时保留磁盘历史并将原因显示为状态卡片。
- 原始堆栈含局部变量和请求内容，只保留 Scheme 文件名和行号。
- 重建成功后投递 models\_updated，触发 app-events 重建 models/default-model
- /login 已更新 auth.json；丢弃旧内存快照后重新初始化。
- 预绑定必须带上 add-dirs：guard 等扩展从 ctx extra 读取额外工作区，
- 漏传会让 TUI 会话整体退化为"只有主工作区"。
- 只有本次登录成功同步的目录可以切换已有模型。
- 同样 arm：否则 ESC 无法中止，残留 aborted 标志还会误结算
- Review 任务活动通知：前台据此仅接管 Review 运行中的模式切换指令；
- 与结算/异常出口的 review\_active #f 配对
- 用可换行的消息卡片提示恢复方式，不结算任务，继续接收同步和切换操作。
- arm 扩展通知：worker 会话内生效（go 起独立 s7 会话），扩展经 ctx.ui.notify
- 输出提示行由此投递回主线程渲染为聊天区状态行（同属会话级注入模式）
- `pi-tui-agent-worker` 初始化基础 cfg 时通过 `pi-cfg-set` 写入 `'gfcode-version`（取自 `(gfcode app version)` 的 `pi-version`），供后续 OpenAI 协议请求构造 `gfcode/<版本号>` User-Agent；派生 cfg（模型切换、eff-box）均保留该键。
- job 级异常边界：cfg 派生、会话文件创建、扩展运行时绑定都在
- pi-tui-run-worker 的 catch 之外执行，抛错会直接终止 worker
- goroutine，TUI 收不到 error / agent\_settled 而永久卡在运行态。
- 这里兜底回投错误并沿用上一份 cfg 继续接收后续 job。

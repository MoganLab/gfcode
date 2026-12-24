# (gfcode app interactive worker-extension-command) 模块函数分类索引

`(gfcode app interactive worker-extension-command)` 提供 worker 的扩展命令执行：
解析注册表中的命令、执行只读会话、处理 fallback 降级重试，并把事件回投给 app。

## 查看函数文档

```bash
gf doc pi-tui-run-extension-command!
gf doc pi-worker-run-extension-command-job!
```

## 函数分类索引

### 扩展命令执行

- `pi-tui-run-extension-command!` - 调用命令 handler，执行只读会话并回传报告或错误事件；隔离窗口覆盖主会话与 fallback 全程，退出后先于报告交付恢复原模型
- `pi-worker-run-extension-command-job!` - worker 的 `extension_command` job 分发，从注册表解析命令并执行
- `make-worker-model-restorer` - 构造恢复模型过程：同步 worker 的 `effective-cfg` 与请求选择快照并发送 `model_restored` 事件给前台 UI；若排空的快照中含未被请求消费的 `model_select` 显式切换，额外投递 `extension_command_notice` 说明已恢复原模型
- `entry-model`：`pi-tui-run-extension-command!` 的可选参数（第 9 个位置参数），透传 `pi-worker-run-extension-command-job!` 从 job 第 4 项取得的提交时模型，经 ctx 传给命令 handler

## 补充说明（源码注释迁移）

- worker --no-session 设置透传给命令 handler，
- 使 auto-review 的修复轮次同样禁用持久化
- worker 执行限额透传：auto-review 的只读审查与可写修复
- 轮次都要遵守 worker CLI 配置的 timeout / session-timeout /
- max-turns，而不是退回 600s 默认
- 命令若提供独立执行窗口，则 session 在该窗口内运行
- （如 code-review 用它抑制自动注入）；缺省直接执行
- fallback-runner 在 handler 调用前就位：命令结算回调可请求
- 一次降级重试（返回 review-retry + 新 prompt/on-finish）
- handler 返回非 review-result（旧占位字符串/#f/异常值）：报错
- 执行命令返回的会话请求；结算回调可请求一次降级重试（review-retry）：
- 用命令提供的新 prompt/on-finish 再跑一次只读 session；
- 重试结算不再接受 retry，避免循环
- 优先经扩展运行时的 active-leaf 写入闸门，保证报告成为活跃会话
- 树的叶子；无运行时写者（如单测构造的裸 cfg）时回退到直接写 sfile
- 扩展审查在独立上下文中运行。若复用主会话文件，下一轮会重新
- 加载只读审查提示词，使用户要求的修复仍受“禁止修改”约束。
- worker 的 extension\_command job 分发：从注册表解析命令并执行；
- 未知命令回投 error 事件并结算。

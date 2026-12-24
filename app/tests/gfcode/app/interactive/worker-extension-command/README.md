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

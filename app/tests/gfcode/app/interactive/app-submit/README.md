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
- `pi-app-try-plan-control!` - 规划态且队列忙碌时把 `/plan`、`/plan --auto`、`/plan --quit` 解析为控制指令写入规划控制通道，不派发 worker；`/plan --do` 在忙碌时不写控制通道，只 flash 提示等待生成结束；非规划态或空闲返回 `#f` 交常规路径
- `pi-app-try-review-control!` - Review 活动且队列忙碌时把无参 `/review`、`/review --auto` 解析为 `(switch . #f)`、`(switch . #t)` 写入 Review 控制通道，不派发 worker、不注入消息、不发送中止信号，并立即提示当前轮结束后生效；非 Review 活动态或带文件/其他参数返回 `#f`

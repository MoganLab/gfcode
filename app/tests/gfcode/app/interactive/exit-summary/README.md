# (gfcode app interactive exit-summary) 模块函数索引

`(gfcode app interactive exit-summary)` 提供退出时打印当前会话统计摘要（时长 / 轮次 / 消息 / token / 缓存 / 模型）的逻辑。

使用时导入：

```scheme
(import (gfcode app interactive exit-summary))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-app-print-exit-summary!
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- 计算退出摘要文本：返回一行式统计，或 #f（无会话文件 / 无助手回合）。
- 
- 会话文件取自 pi-app-session-file：--resume 启动或 /resume 切换后由
- make-pi-app / session\_resumed 直接记录；新建/--continue 会话则由 worker
- 首次处理消息时惰性创建并回投 session\_file 事件记录。因此仅当本轮确有
- 消息往来（worker 已回投路径）才输出摘要；启动后未发消息即退出时
- pi-app-session-file 仍为 #f，返回 #f 不打印，避免误用上一次会话。
- \--no-session 或无助手回合时同样返回 #f。任何异常都返回 #f。
- 仅当本轮确有助手回合时才生成摘要，避免空会话噪声
- 退出时打印最后一个 session 的统计摘要。仅标准终端执行，与
- pi-app-print-transcript! 同样避免虚拟终端噪声；任何异常都不影响退出。

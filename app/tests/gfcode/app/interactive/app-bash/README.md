# (gfcode app interactive app-bash) 模块函数索引

`(gfcode app interactive app-bash)` 提供应用层 ! 开头的 Bash 命令执行交互流程。

使用时导入：

```scheme
(import (gfcode app interactive app-bash))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc <函数名>
```

## 函数分类索引

详见当前目录下的单元测试用例。

## 补充说明（源码注释迁移）

- ! 命令结果注入上下文（对齐 pi recordBashResult）：经 record-sink 回调；
- 默认投递 (bash\_record cmd text code) 任务到 jobs-chan，由后台 worker
- 写入会话文件（忙时在通道排队，对齐 pi 流式期间延迟注入的语义）
- 是否有 ! 命令在运行（含已派发尚未开始执行的排队命令）：
- ESC 中止 ! 命令与退出中止的门控（对齐上游 isBashRunning）；
- 无命令运行时不发信号，避免陈旧信号误伤下一个命令
- 执行 bash 命令并上屏卡片（对齐 pi handleBashCommand）：同步 handler
- （测试接缝）直接回填；生产路径派发到后台 worker，完成后经
- event-chan 发 bash\_complete 事件由 poll-events! 回填。
- excluded?（!! 前缀）时仅显示不注入上下文（对齐 pi excludeFromContext）
- 清空输入框（触发 on-change → 退出 bash 模式、恢复边框颜色）
- Ctrl+O 全局切换 bash 卡片展开/折叠（对齐 pi toggleToolOutputExpansion）
- 同时覆盖 ! 命令卡片与模型工具调用卡片；切换后显示
- "Tool output: expanded/collapsed" 状态行（对齐上游 showStatus，
- 已改进：不依赖末尾位置）：chat 中已有状态卡片时原地更新消息，
- 连续切换与中间插入新卡片后再切换均复用同一条，从始至终只有一条。
- 返回切换后的展开状态

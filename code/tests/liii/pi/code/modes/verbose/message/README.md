# (liii pi code modes verbose message) 模块函数分类索引

`(liii pi code modes verbose message)` 提供 verbose 模式的消息缓冲、按行输出、尾部刷新，以及 message 事件（start/update/end）的辅助处理逻辑。

使用时导入：

```scheme
(import (liii pi code modes verbose message))
```

## 查看函数文档

```bash
gf doc display-message-line
gf doc flush-message-lines
gf doc flush-message-tail
```

## 函数分类索引

### 消息缓冲与输出
- `display-message-line` - 输出消息一行，首行带 💬 前缀，续行不带
- `flush-message-lines` - 合并增量后按 \n 逐行打印并更新缓冲
- `flush-message-tail` - message 结束时打印剩余尾部并复位缓冲


## 补充说明（源码注释迁移）

- 本条消息的第一行带 💬 前缀，续行直接输出。合并增量后遇到 `\n` 就立即打印完整行。message 结束时打印剩余未换行的尾部并复位缓冲。
- 实测 pi (JSON mode) 的 wire 顺序：assistant 的 message_update 增量先于 message_start(assistant) 到达，因此仅对 user 角色重置缓冲，避免清空尚未 flush 的助手文本（toolResult 同理）。流式思考未正常结束（如请求被截断/中断）时兜底收尾避免思考状态悬挂到下一轮。

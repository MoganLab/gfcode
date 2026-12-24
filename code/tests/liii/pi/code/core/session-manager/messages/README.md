# (liii pi code core session-manager messages) 模块函数分类索引

`(liii pi code core session-manager messages)` 提供会话条目到上下文消息的映射能力。

使用时导入：

```scheme
(import (liii pi code core session-manager messages))
```

## 查看函数文档

```bash
gf doc pi-entry-to-context-messages
```

## 函数分类索引

### 消息映射
- `pi-entry-to-context-messages` - 将会话条目映射为上下文消息


## 补充说明（源码注释迁移）

- 会话条目的字段访问兼容字符串键与符号键，缺失时返回 `#f`。JSON true 解析为符号 true，布尔字段需同时兼容符号与 `#t`。旧会话兜底：content 缺失或为 JSON null 时按 role 降级为空内容（对齐上游 lax content 处理：user 降级为 `""`，其余降级为 `'()`）。
- 将单条已解析的会话条目映射为零条或一条 LLM 上下文消息（纯函数无 I/O）：message 条目按 role 分派，user/assistant/toolResult 转为对应记录；bashExecution 转为 user 文本（命令 + 围栏输出 + 非零退出码行），excludeFromContext（`!!` 前缀）返回空列表不进入 LLM 上下文；compaction/session 及未知 type 均返回空列表；content 缺失、为 null 或为空块列表时降级为空内容不抛异常。

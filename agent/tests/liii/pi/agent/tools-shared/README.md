# (liii pi agent tools-shared) 模块函数索引

`(liii pi agent tools-shared)` 提供工具调用批次分发共享的小工具：
字段提取与结果文本/块抽取，供 `(liii pi agent tools)` 与
`(liii pi agent tools-exec)` 共用；对外经 `(liii pi agent tools)` 重导出。

使用时导入：

```scheme
(import (liii pi agent tools-shared))
```

## 查看函数文档

使用以下命令查看函数文档和测试用例：

```bash
gf doc pi-agent-assoc-val
```

## 函数分类索引

### 键值与内容提取
- `pi-agent-assoc-val` - 兼容符号键与字符串键的 alist 安全取值
- `pi-first-block-from-content` - 从消息 content 中安全提取首个数据块
- `pi-extract-tool-result-text` - 从工具执行结果中提取纯文本输出
- `extract-assistant-text` - 从 Assistant 消息中提取并合并所有文本块

### 消息构造
- `pi-make-tool-result-msg` - 构造单条 toolResult 消息对象
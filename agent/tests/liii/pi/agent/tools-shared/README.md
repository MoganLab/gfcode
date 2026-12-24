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
  - `obj` 可能是执行器返回的任意形状（字符串 / `#f` / vector / 非 alist 的 pair
    如 `(1 2)`、`("a" "b")`、点对）：非 alist 时直接返回默认值，不让 `assoc`
    抛 `type-error` 拖垮调用方。
- `pi-first-block-from-content` - 从消息 content 中安全提取首个数据块
  - 首元素为字符串时也转文本块，避免字符串列表 content 被当作无块。
- `pi-extract-tool-result-text` - 从工具执行结果中提取纯文本输出
- `extract-assistant-text` - 从 Assistant 消息中提取并合并所有文本块

### 消息构造
- `pi-make-tool-result-msg` - 构造单条 toolResult 消息对象
  - `%single-object-content?` / `%content->block-list`：content 是单个对象
    （alist：首项的键为原子）时整体转一个块；列表 / 向量则逐元素归一化，
    字符串元素转文本块，避免把 `("hello")` 这类非 alist 的 pair 整体交给
    `assoc` 抛 `type-error`。

### 错误与辅助
- `%format-error-info` - 将异常 info 格式化为可读文本
  - `(error 'boom "msg")` 的 info 为 `(("msg"))`，需递归拆包取字符串；
    s7 原生错误（如 `type-error`）的 info 为（格式串 . 参数），用 `format` 插值；
    插值失败时退回 `object->string`，保证格式化本身不再抛异常。
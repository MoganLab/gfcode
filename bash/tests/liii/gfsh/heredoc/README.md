# (liii gfsh heredoc) here-document 读取模块

`<<MARKER` 形式 here-document 的正文读取：从 marker 后的换行起逐行
收集，直到独占一行的 marker（或文本末尾）。正文整体消费，不经分词。

使用时导入：

```scheme
(import (liii gfsh heredoc))
```

## 常见用法示例

```scheme
;; 返回 (values token next-pos)
(read-heredoc "cat <<EOF\nhello\nEOF\n" 4 20)
;; => (HEREDOC "hello\n") 与 20
```

## 函数分类索引

### 一、正文读取

- `read-heredoc` - 读取 `<<MARKER` 的正文，产出 `(HEREDOC body)` token

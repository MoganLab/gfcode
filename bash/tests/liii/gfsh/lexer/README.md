# (liii gfsh lexer) 词法分析器

负责将 Bash 命令文本解析为 Token 词法单元流。

使用时导入：

```scheme
(import (liii gfsh lexer))
```

## 常见用法示例

```scheme
;; 示例1：解析基础命令
(tokenize-bash "echo hello world")
;; => '((WORD "echo") (WORD "hello") (WORD "world"))

;; 示例2：解析重定向与管道
(tokenize-bash "ls | grep foo > out.txt")
```

## 函数分类索引

### 一、词法分词

- `tokenize-bash` - 将 bash 文本分词为 token 流

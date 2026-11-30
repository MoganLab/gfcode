# (liii gfsh parser) 正向解析模块

负责将 Bash 命令文本解析为规范的 sh-stem 抽象语法树。

使用时导入：

```scheme
(import (liii gfsh parser))
```

## 常见用法示例

```scheme
;; 示例1：解析单条命令
(bash->sh-stem "git status")
;; => '(git "status")

;; 示例2：解析管道与命令组合
(bash->sh-stem "ls | grep foo && echo ok")
;; => '(sh-and (sh-pipe (ls) (grep "foo")) (echo "ok"))

;; 示例3：解析重定向
(bash->sh-stem "cat <<EOF\nhello\nEOF")
;; => '(sh-in (sh-heredoc "hello\n") (cat))
```

## 函数分类索引

### 一、正向解析

- `bash->sh-stem` - 将 bash 命令行文本解析为 sh-stem 语法树

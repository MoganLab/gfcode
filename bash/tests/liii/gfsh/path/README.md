# (liii gfsh path) 路径节点模块

Bash domain 中描述明显路径形态的 AST 节点 `sh-path`，只表达“该 Shell word 具有路径形态”，不决定参数用途、读写权限或平台转换。默认展开保留原始路径字符串，不调用任何 Windows 路径映射。

使用时导入：

```scheme
(import (liii gfsh path))
```

## 常见用法示例

```scheme
;; 构造路径节点
(sh-path "/tmp/a.txt")
;; => (sh-path "/tmp/a.txt")

;; 判定与取值
(sh-path? '(sh-path "/tmp/a.txt"))
;; => #t
(sh-path-value '(sh-path "/tmp/a.txt"))
;; => "/tmp/a.txt"

;; 路径形态识别
(sh-path-like-string? "/d/project")
;; => #t
(sh-path-like-string? "README.md")
;; => #f
```

## 函数分类索引

### 一、节点构造与访问

- `sh-path` - 构造 sh-path 节点
- `sh-path?` - 判定是否为 sh-path 节点
- `sh-path-value` - 取节点内路径字符串

### 二、路径形态识别

- `sh-path-like-string?` - 判断字符串是否具有明显路径形态

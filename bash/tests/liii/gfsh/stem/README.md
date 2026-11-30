# (liii gfsh stem) 逆向生成模块

负责将 sh-stem 结构逆向生成为规范的 Bash 命令文本。

使用时导入：

```scheme
(import (liii gfsh stem))
```

## 常见用法示例

```scheme
;; 示例1：单条命令
(sh-stem->bash '(echo "hello" "world"))
;; => "echo hello world"

;; 示例2：命令组合
(sh-stem->bash '(sh-and (git "add" ".") (git "commit" "-m" "x")))
;; => "git add . && git commit -m \"x\""

;; 示例3：重定向
(sh-stem->bash '(sh-out "out.txt" (git "status")))
;; => "git status > out.txt"
```

## 函数分类索引

### 一、逆向生成

- `sh-stem->bash` - 将 sh-stem 结构逆向还原为 Bash 文本

# (liii gfsh eval) 执行器模块

负责对 sh-stem 语法树或脚本文件进行求值调度与跨平台子进程派生。

使用时导入：

```scheme
(import (liii gfsh eval))
```

## 常见用法示例

```scheme
;; 示例1：执行内建命令
(sh-stem-eval '(echo "hello" "world"))

;; 示例2：执行组合命令
(sh-stem-eval '(sh-and (echo "step 1") (echo "step 2")))

;; 示例3：安全沙箱（拦截 rm 命令）
(sh-stem-eval '(rm "-rf" "temp"))
;; => 触发安全异常，拒绝执行并指引使用 trash
```

## 函数分类索引

### 一、执行调度

- `sh-stem-eval` - 执行 sh-stem AST
- `sh-stem-eval-file` - 读取并执行 .sh.stem 脚本文件（支持多顶层节点）
- `sh-stem-read-all` - 从端口读取全部顶层节点，多节点包成 sh-seq

# (liii gfsh exit) exit 内建命令

以异常实现非局部跳转：`exit` 从命令树任意嵌套深度立即终止当前 shell 边界，
把退出码带回，后续命令一律不执行（与 bash exit 语义一致）。顶层脚本、子 shell
`( ... )` 与命令替换 `$(...)` 各自设边界捕获该异常，隔离 exit，不外泄到外层
shell。

使用时导入：

```scheme
(import (liii gfsh exit))
```

## 常见用法示例

```scheme
;; 示例1：exit N 立即终止当前边界，后续命令不执行
(sh-stem-eval '(sh-seq (echo "a") (exit "5") (echo "unreachable")))
;; => 5

;; 示例2：子 shell 隔离，exit 不外泄，外部继续执行
(sh-stem-eval '(sh-seq (gfsh (exit "42")) (echo "after")))
;; => 0

;; 示例3：手工设置 shell 边界接住 exit
(call-with-exit-boundary (lambda () (eval-exit '("42"))))
;; => 42
```

## 设计要点

- 异常载体为 `(error 'gfsh-exit code)`，irritants 为 `(code)`，故边界捕获处用
  `(car (cadr handler-args))` 取退出码。
- 退出码语义（实测与 bash 一致）：无参数 → 0；`exit N` → N mod 256
  （256→0、-1→255）；非数字参数 → stderr 报
  `gfsh: exit: ARG: numeric argument required`，退出码 2。
- 边界只捕获 `gfsh-exit`，其它异常继续向外抛出，不吞错误。

## 函数分类索引

### 一、exit 内建命令

- `eval-exit` - 求值 `exit` 内建命令，抛出 gfsh-exit 异常携带退出码

### 二、异常与边界

- `gfsh-exit-code` - 从 gfsh-exit 异常 handler 参数中取出退出码
- `call-with-exit-boundary` - shell 边界：捕获 gfsh-exit 并返回退出码

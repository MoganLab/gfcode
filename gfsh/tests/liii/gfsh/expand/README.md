# (liii gfsh expand) 命令替换与参数展开

从 `eval.scm` 抽出的展开簇，负责命令替换（`$(...)` / `sh-cmd`）与参数展开（`sh-ref` / `sh-concat` / `sh-cmd`）。

## 设计背景

`define-library` 不支持循环 import。展开簇与求值簇存在依赖环：`eval-cmd-for-output` 需要调公开的 `sh-stem-eval`（命令替换里的嵌套命令也要过安全扫描），而求值簇（command/pipe/job 等）又依赖展开。破环关键：导出函数带 `ev` 回调参数，`ev` 必须是公开的 `sh-stem-eval`（内含 `sh-check-safety!`），不能误传 `sh-stem-eval-with-opts`——否则 `$(rm -rf /)` 这类嵌套载荷会绕过安全检查。

## 函数分类索引

### 一、命令替换

- `eval-cmd-for-output` - 求值命令并返回其标准输出（剔除尾部空白）

### 二、参数展开

- `expand-arg-list` - 展开参数列表，sh-cmd 节点做命令替换并按空白分词

## 使用时导入

```scheme
(import (liii gfsh expand))
```

## 常见用法示例

```scheme
;; 命令替换：ev 回调传入公开 sh-stem-eval
(eval-cmd-for-output '(echo "hello") sh-stem-eval)  ; => "hello"

;; 参数展开：sh-cmd 按空白分词
(expand-arg-list '("head" (sh-cmd (echo "a b"))) sh-stem-eval)
; => '("head" "a" "b")
```

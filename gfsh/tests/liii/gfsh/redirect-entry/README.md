# (liii gfsh redirect-entry) 重定向作用域栈帧条目

为重定向作用域栈提供单帧条目类型，登记一个文件目标及其是否已落盘，用 `define-record-type` 替代原先 `(target . written?)` 点对。

## 设计背景

`eval.scm` 重定向作用域栈（`%redirect-frames`）此前用 `(target . written?)` 点对 alist 承载单帧条目，`cdr` 当布尔标志、`set-cdr!` 修改，语义不直观，且对裸 pair 裸用 `car`/`cdr` 无类型安全。改用 `define-record-type`：

- 具名字段让读写意图清晰（`redirect-entry-target` / `redirect-entry-written?` 替代 `car` / `cdr`）；
- mutable 字段收敛 mutation 点（`redirect-entry-written?-set!` 替代 `set-cdr!`）；
- 类型安全：accessor/修改器作用于非条目对象时报 `type-error`，而非对裸 pair 裸用 `car`/`cdr`。

## 字段语义

- **target**：重定向指向的文件路径（字符串）。opts 中符号目标如 `'stdout` / `'discard` 不进帧，故 `target` 恒为字符串。
- **written?**：是否已落盘。初值为 `truncate?`（覆盖写目标在作用域入口已被截断为空，等价于"已落盘"）；命令实际写入后置 `#t`（见 `redirect-entry-written?-set!`），其后同目标改追加模式，模拟 bash 整组共享同一已打开 fd 的不截断语义。

## 使用时导入

```scheme
(import (liii gfsh redirect-entry))
```

## 常见用法示例

```scheme
;; 示例1：构造条目并读写
(define e (make-redirect-entry "out.txt" #f))
(redirect-entry-target e)        ; => "out.txt"
(redirect-entry-written? e)      ; => #f
(redirect-entry-written?-set! e #t)
(redirect-entry-written? e)      ; => #t

;; 示例2：类型判断
(redirect-entry? e)              ; => #t
(redirect-entry? (cons "x" #f))  ; => #f（普通点对不再被误判）
```

## 函数分类索引

### 一、构造与谓词

- `make-redirect-entry` - 构造一个重定向作用域栈帧条目
- `redirect-entry?` - 判断对象是否为 redirect-entry 条目

### 二、字段访问与修改

- `redirect-entry-target` - 读取条目的文件目标
- `redirect-entry-written?` - 读取条目是否已落盘
- `redirect-entry-written?-set!` - 标记条目已落盘

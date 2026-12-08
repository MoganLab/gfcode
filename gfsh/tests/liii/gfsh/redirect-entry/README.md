# (liii gfsh redirect-entry) 重定向作用域栈帧条目

负责为重定向作用域栈提供单帧条目类型，登记一个文件目标及其是否已落盘，用 `define-record-type` 替代原先 `(target . written?)` 点对。

使用时导入：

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

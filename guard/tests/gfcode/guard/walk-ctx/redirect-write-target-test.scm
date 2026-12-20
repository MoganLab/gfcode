;; redirect-write-target
;; 将重定向目标转为写目标：绝对路径字符串、unknown-write-target 或 #f（非写操作）。
;;
;; 语法
;; ----
;; (redirect-write-target op target ctx)
;;
;; 参数
;; ----
;; op : symbol?
;; 重定向种类：sh-in、sh-out、sh-append、sh-err 等。
;; target : any?
;; 重定向目标节点。
;; ctx : 上下文向量
;;
;; 返回值
;; ----
;; string? 或 symbol? 或 #f
;; #f 表示无写操作（输入重定向、2>&1、/dev/null）；绝对路径表示确定写目标；
;; unknown-write-target 表示存在写操作但无法静态确定。

(import (scheme base) (liii check) (liii path) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(define ctx (make-ctx "/ws"))

;; 输入重定向不产生写目标。
(check (redirect-write-target 'sh-in "in.txt" ctx) => #f)
;; 2>&1 合并到 stdout 不产生写目标。
(check (redirect-write-target 'sh-err 'stdout ctx) => #f)
;; /dev/null 不产生写目标。
(check (redirect-write-target 'sh-out "/dev/null" ctx) => #f)
;; 确定写目标解析为绝对路径，basename 不变。
(check (path-name (path (redirect-write-target 'sh-out "a.txt" ctx)))
  =>
  "a.txt"
) ;check
;; 不可静态展开的目标返回 unknown-write-target。
(check (redirect-write-target 'sh-out '(sh-cmd "mktemp") ctx)
  =>
  unknown-write-target
) ;check

(check-report)

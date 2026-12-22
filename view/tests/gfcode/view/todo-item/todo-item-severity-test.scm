;; todo-item-severity
;; 读取待办记录的严重程度展示字符串。
;;
;; 语法
;; ----
;; (todo-item-severity item)
;;
;; 参数
;; ----
;; item : todo-item?
;; 待办记录。
;;
;; 返回值
;; ----
;; string | #f
;; 构造时传入的已格式化严重程度，未提供时为 #f。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(check (todo-item-severity (make-todo-item 1 "A" 'pending "Critical"))
  =>
  "Critical"
) ;check
(check (todo-item-severity (make-todo-item 1 "A" 'pending "High")) => "High")
(check (todo-item-severity (make-todo-item 1 "A" 'pending)) => #f)
(check (todo-item-severity (make-todo-item 1 "A" 'pending #f)) => #f)

(check-report)

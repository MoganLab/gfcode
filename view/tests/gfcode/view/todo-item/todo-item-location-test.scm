;; todo-item-location
;; 读取待办记录的位置展示字符串。
;;
;; 语法
;; ----
;; (todo-item-location item)
;;
;; 参数
;; ----
;; item : todo-item?
;; 待办记录。
;;
;; 返回值
;; ----
;; string | #f
;; 构造时传入的已格式化位置，如 "worker.scm:246"，未提供时为 #f。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(check (todo-item-location (make-todo-item 1 "A" 'pending "High" "worker.scm:246"))
  =>
  "worker.scm:246"
) ;check
(check (todo-item-location (make-todo-item 1 "A" 'pending "High" "render.scm"))
  =>
  "render.scm"
) ;check
(check (todo-item-location (make-todo-item 1 "A" 'pending)) => #f)
(check (todo-item-location (make-todo-item 1 "A" 'pending "High" #f)) => #f)

(check-report)

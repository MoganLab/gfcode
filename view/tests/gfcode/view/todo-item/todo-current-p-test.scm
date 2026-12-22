;; todo-current?
;; 判断待办记录是否处于进行中状态。
;;
;; 语法
;; ----
;; (todo-current? item)
;;
;; 参数
;; ----
;; item : todo-item?
;; 待办记录。
;;
;; 返回值
;; ----
;; boolean?
;; 仅当 status 为 in-progress 时返回 #t，其余五种状态返回 #f。
;; 不根据标题或自然语言推断状态。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(check (todo-current? (make-todo-item 1 "A" 'in-progress)) => #t)
(check (todo-current? (make-todo-item 1 "A" 'pending)) => #f)
(check (todo-current? (make-todo-item 1 "A" 'done)) => #f)
(check (todo-current? (make-todo-item 1 "A" 'skipped)) => #f)
(check (todo-current? (make-todo-item 1 "A" 'failed)) => #f)
(check (todo-current? (make-todo-item 1 "A" 'unconfirmed)) => #f)

(check-catch 'type-error (todo-current? '()))
(check-catch 'type-error (todo-current? #f))
(check-catch 'type-error (todo-current? "in-progress"))

(check-report)

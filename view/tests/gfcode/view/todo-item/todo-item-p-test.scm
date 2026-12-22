;; todo-item?
;; 判断对象是否为待办展示记录。
;;
;; 语法
;; ----
;; (todo-item? value)
;;
;; 参数
;; ----
;; value : any?
;; 任意对象。
;;
;; 返回值
;; ----
;; boolean?
;; 仅当 value 由 make-todo-item 构造时返回 #t。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(check-true (todo-item? (make-todo-item 1 "A" 'pending)))
(check-false (todo-item? '()))
(check-false (todo-item? 1))
(check-false (todo-item? "A"))
(check-false (todo-item? #f))
(check-false (todo-item? '(id . 1)))
(check-false (todo-item? (list 'todo-item 1 "A" 'pending)))

(check-report)

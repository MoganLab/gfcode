;; todo-item-id
;; 读取待办记录的业务层原始编号。
;;
;; 语法
;; ----
;; (todo-item-id item)
;;
;; 参数
;; ----
;; item : todo-item?
;; 待办记录。
;;
;; 返回值
;; ----
;; 正整数
;; 构造时传入的原始编号，不要求连续。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(check (todo-item-id (make-todo-item 1 "A" 'pending)) => 1)
(check (todo-item-id (make-todo-item 7 "G" 'pending)) => 7)
(check (todo-item-id (make-todo-item 10 "第 10 项" 'pending)) => 10)

(check-report)

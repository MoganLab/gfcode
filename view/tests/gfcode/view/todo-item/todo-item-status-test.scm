;; todo-item-status
;; 读取待办记录的状态符号，取值为六种合法状态之一。
;;
;; 语法
;; ----
;; (todo-item-status item)
;;
;; 参数
;; ----
;; item : todo-item?
;; 待办记录。
;;
;; 返回值
;; ----
;; symbol
;; pending、in-progress、done、skipped、failed 或 unconfirmed 之一。

(import (scheme base) (liii check) (gfcode view todo-item))
(check-set-mode! 'report-failed)

(check (todo-item-status (make-todo-item 1 "A" 'pending)) => 'pending)
(check (todo-item-status (make-todo-item 1 "A" 'in-progress)) => 'in-progress)
(check (todo-item-status (make-todo-item 1 "A" 'done)) => 'done)
(check (todo-item-status (make-todo-item 1 "A" 'skipped)) => 'skipped)
(check (todo-item-status (make-todo-item 1 "A" 'failed)) => 'failed)
(check (todo-item-status (make-todo-item 1 "A" 'unconfirmed)) => 'unconfirmed)

(check-report)

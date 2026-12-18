;; todo-lines
;; 把待办清单渲染为带序号与勾选符号的展示行。
;;
;; 语法
;; ----
;; (todo-lines s)
;;
;; 参数
;; ----
;; s : plan-state 规划状态。
;;
;; 返回值
;; ----
;; list
;; 每项形如 "1. ✓ 文本"（完成）或 "2. ☐ 文本"（未完成）的字符串列表。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define plan (accept-plan (toggle-plan initial-state '("read")) '("A" "B")))
(check (todo-lines plan) => '("1. ☐ A" "2. ☐ B"))

(define done (mark-progress (start-execution plan) "[DONE:1]" #f))
(check (todo-lines done) => '("1. ✓ A" "2. ☐ B"))
(check (todo-lines initial-state) => '())

(check-report)

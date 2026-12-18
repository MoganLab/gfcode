;; start-execution
;; 将规划态转为执行态，保留待办与保存工具。
;;
;; 语法
;; ----
;; (start-execution s)
;;
;; 参数
;; ----
;; s : plan-state 规划态状态。
;;
;; 返回值
;; ----
;; plan-state
;; mode 为 executing 的新状态，待办与保存工具不变。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define plan (accept-plan (toggle-plan initial-state '("read")) '("A")))

(define exec (start-execution plan))
(check (executing? exec) => #t)
(check (todos exec) => (todos plan))
(check (saved-tools exec) => (saved-tools plan))

(check-report)

;; executing?
;; 判断状态是否处于执行态。
;;
;; 语法
;; ----
;; (executing? s)
;;
;; 参数
;; ----
;; s : plan-state 规划状态。
;;
;; 返回值
;; ----
;; boolean
;; mode 为 executing 时为 #t。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define plan (accept-plan (toggle-plan initial-state '("read")) '("Step")))
(check (executing? (start-execution plan)) => #t)
(check (executing? plan) => #f)

(check-report)

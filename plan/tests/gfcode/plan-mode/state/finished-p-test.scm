;; finished?
;; 判断执行态下所有步骤是否均已完成。
;;
;; 语法
;; ----
;; (finished? s)
;;
;; 参数
;; ----
;; s : plan-state 规划状态。
;;
;; 返回值
;; ----
;; boolean
;; 处于执行态且待办非空且全部完成时为 #t。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define exec
  (start-execution (accept-plan (toggle-plan initial-state '("read")) '("A" "B")))
) ;define
(check (finished? exec) => #f)
(check (finished? (mark-progress exec "All steps are done." #t)) => #t)
(check (finished? initial-state) => #f)

(check-report)

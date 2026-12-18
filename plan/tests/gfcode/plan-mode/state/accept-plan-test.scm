;; accept-plan
;; 在规划态下记录用户确认的计划步骤。
;;
;; 语法
;; ----
;; (accept-plan s lines)
;;
;; 参数
;; ----
;; s : plan-state 规划态状态。
;;
;; lines : list 步骤文本字符串列表。
;;
;; 返回值
;; ----
;; plan-state
;; 仍处于规划态、携带未完成待办项的新状态；保存的工具不变。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define tools '("read" "write"))

(define plan (accept-plan (toggle-plan initial-state tools) '("A" "B")))
(check (planning? plan) => #t)
(check (saved-tools plan) => tools)
(check (map car (todos plan)) => '("A" "B"))
(check (map cdr (todos plan)) => '(#f #f))

(check-report)

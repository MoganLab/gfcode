;; todos
;; 读取状态中的待办清单。
;;
;; 语法
;; ----
;; (todos s)
;;
;; 参数
;; ----
;; s : plan-state 规划状态。
;;
;; 返回值
;; ----
;; list
;; 待办项列表，每项为 (text . completed?) 点对。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define plan (accept-plan (toggle-plan initial-state '("read")) '("A" "B")))
(check (length (todos plan)) => 2)
(check (map car (todos plan)) => '("A" "B"))
(check (map cdr (todos plan)) => '(#f #f))
(check (todos initial-state) => '())

(check-report)

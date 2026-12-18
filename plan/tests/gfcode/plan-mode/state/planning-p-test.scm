;; planning?
;; 判断状态是否处于规划态。
;;
;; 语法
;; ----
;; (planning? s)
;;
;; 参数
;; ----
;; s : plan-state 规划状态。
;;
;; 返回值
;; ----
;; boolean
;; mode 为 planning 时为 #t。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)
(check (planning? (toggle-plan initial-state '("read"))) => #t)
(check (planning? initial-state) => #f)

(check-report)

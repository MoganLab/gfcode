;; initial-state
;; 返回常规态的初始规划状态。
;;
;; 语法
;; ----
;; initial-state
;;
;; 参数
;; ----
;; 无（绑定值）。
;;
;; 返回值
;; ----
;; plan-state
;; mode 为 normal、工具与待办均为空的初始状态。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)
(check (not (planning? initial-state)) => #t)
(check (not (executing? initial-state)) => #t)
(check (todos initial-state) => '())
(check (saved-tools initial-state) => '())

(check-report)

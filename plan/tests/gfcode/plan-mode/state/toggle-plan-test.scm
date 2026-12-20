;; toggle-plan
;; 在常规态与规划态之间切换。
;;
;; 语法
;; ----
;; (toggle-plan s tools [model])
;;
;; 参数
;; ----
;; s : plan-state 当前状态。
;;
;; tools : list 进入规划态时需保存的工具列表。
;; model : 可选的 (provider . model-id) 字符串对，默认为 #f。
;;
;; 返回值
;; ----
;; plan-state
;; 常规态切换为携带保存工具的规划态；规划态切换回空初始状态。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define tools '("read" "write"))

(define plan (toggle-plan initial-state tools))
(check (planning? plan) => #t)
(check (saved-tools plan) => tools)
(check (todos plan) => '())
(check (toggle-plan plan tools) => initial-state)

(check-report)

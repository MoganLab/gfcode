;; saved-tools
;; 读取进入规划态前保存的工具列表。
;;
;; 语法
;; ----
;; (saved-tools s)
;;
;; 参数
;; ----
;; s : plan-state 规划状态。
;;
;; 返回值
;; ----
;; list
;; 进入规划态前保存的工具名字符串列表；常规态为空。

(set! *load-path* (append '("../ai") *load-path*))
(import (scheme base) (liii check) (gfcode plan-mode state))
(check-set-mode! 'report-failed)

(define tools '("read" "write"))
(check (saved-tools (toggle-plan initial-state tools)) => tools)
(check (saved-tools initial-state) => '())

(check-report)

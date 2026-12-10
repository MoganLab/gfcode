;; pi-disable-guard!
;; 置位进程级 --no-guard 开关，使 discovery 过滤掉 guard 扩展。
;;
;; 语法
;; ----
;; (pi-disable-guard!)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; unspecified
;; 置位后 pi-guard-disabled? 返回 #t，pi-discover-extensions 不再返回
;; guard 扩展入口 (gfcode guard index)。
;; 只置位进程内 flag，不写环境变量：子进程（如 agent 启动的 gf pi）
;; 不会继承 no-guard。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii pi code core extensions discovery)
) ;import

(check-set-mode! 'report-failed)

;; 置位前为 #f，置位后为 #t（幂等）。
(check-false (pi-guard-disabled?))
(pi-disable-guard!)
(check-true (pi-guard-disabled?))
(pi-disable-guard!)
(check-true (pi-guard-disabled?))

;; 不写环境变量：子进程不继承，agent 启动的 gf pi 仍带 guard。
(check-false (get-environment-variable "PI_NO_GUARD"))

(check-report)

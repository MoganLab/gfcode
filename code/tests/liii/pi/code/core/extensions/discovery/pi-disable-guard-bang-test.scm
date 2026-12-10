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

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii os)
  (liii pi code core extensions discovery)
) ;import

(check-set-mode! 'report-failed)

;; 清理环境，避免 PI_NO_GUARD 外部置位污染断言。
(unsetenv "PI_NO_GUARD")

;; 置位前为 #f，置位后为 #t（幂等）。
(check-false (pi-guard-disabled?))
(pi-disable-guard!)
(check-true (pi-guard-disabled?))
(pi-disable-guard!)
(check-true (pi-guard-disabled?))

;; 置位会同步写环境变量 PI_NO_GUARD，供 go worker 等独立会话感知。
(check (get-environment-variable "PI_NO_GUARD") => "1")

;; 仅环境变量置位（如新 worker 会话，进程内 flag 未设）也判定为禁用。
(unsetenv "PI_NO_GUARD")
(putenv "PI_NO_GUARD" "1")
(check-true (pi-guard-disabled?))
(unsetenv "PI_NO_GUARD")

(check-report)

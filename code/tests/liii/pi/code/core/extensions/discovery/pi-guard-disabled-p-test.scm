;; pi-guard-disabled?
;; 查询 --no-guard 开关是否生效。
;;
;; 语法
;; ----
;; (pi-guard-disabled?)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; boolean?
;; 已调用 pi-disable-guard!，或进程 argv 含 --no-guard 时返回 #t，
;; 否则返回 #f。go 起的独立 worker 会话看不到主会话的进程内 flag，
;; 但与主会话共享 argv，故 worker 也能据此识别 --no-guard。
;; 环境变量不参与判定。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii os)
  (liii pi code core extensions discovery)
) ;import

(check-set-mode! 'report-failed)

;; 环境变量不参与判定：置位 PI_NO_GUARD 也不禁用 guard，
;; 避免 agent 启动的子进程继承 no-guard。
(putenv "PI_NO_GUARD" "1")
(check-false (pi-guard-disabled?))
(unsetenv "PI_NO_GUARD")

;; 初始为 #f；pi-disable-guard! 置位后为 #t。
(check-false (pi-guard-disabled?))
(pi-disable-guard!)
(check-true (pi-guard-disabled?))

(check-report)

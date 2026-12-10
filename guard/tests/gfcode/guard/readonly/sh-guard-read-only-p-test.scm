;; sh-guard-read-only?
;; 查询 --read-only 开关是否生效。
;;
;; 语法
;; ----
;; (sh-guard-read-only?)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; boolean?
;; 已调用 sh-guard-read-only!，或进程 argv 含 --read-only 时返回 #t，
;; 否则返回 #f。go 起的独立 worker 会话看不到主会话的进程内 flag，
;; 但与主会话共享 argv，故 worker 也能据此识别 --read-only。
;; 环境变量不参与判定。

(import (scheme base)
  (scheme process-context)
  (liii check)
  (liii os)
  (gfcode guard readonly)
) ;import

(check-set-mode! 'report-failed)

;; 环境变量不参与判定：置位 PI_READ_ONLY 也不开启 read-only，
;; 避免 agent 启动的子进程继承 read-only。
(putenv "PI_READ_ONLY" "1")
(check-false (sh-guard-read-only?))
(unsetenv "PI_READ_ONLY")

;; 初始为 #f；sh-guard-read-only! 置位后为 #t。
(check-false (sh-guard-read-only?))
(sh-guard-read-only!)
(check-true (sh-guard-read-only?))

(check-report)

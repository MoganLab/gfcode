;; sh-guard-read-only!
;; 置位进程级 --read-only 开关，使 bash 工具对写文件/目录的命令拦截。
;;
;; 语法
;; ----
;; (sh-guard-read-only!)
;;
;; 参数
;; ----
;; 无
;;
;; 返回值
;; ----
;; unspecified
;; 置位后 sh-guard-read-only? 返回 #t。只置位进程内 flag，不写环境变量：
;; 子进程（如 agent 启动的 gf pi）不会继承 read-only。
;; go 起的 worker 与主会话共享 argv，可从 (command-line) 兜底识别
;; --read-only，故 worker 会话同样生效。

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

;; 初始为 #f；sh-guard-read-only! 置位后为 #t（幂等）。
(check-false (sh-guard-read-only?))
(sh-guard-read-only!)
(check-true (sh-guard-read-only?))
(sh-guard-read-only!)
(check-true (sh-guard-read-only?))

(check-report)

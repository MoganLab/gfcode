;; pi-startup-timer
;; 创建一个从现在计时到调用回调时的阶段计时器。
;;
;; 语法
;; ----
;; (pi-startup-timer name)
;;
;; 参数
;; ----
;; name : string，日志阶段名。
;;
;; 返回值
;; ----
;; 关闭时为 #f；开启时返回无参过程，调用时记录耗时。

(import (liii check) (liii os) (gfcode app cli startup-profile))
(check-set-mode! 'report-failed)
(unsetenv "PI_STARTUP_PROFILE")
(check (pi-startup-timer "test") => #f)
(putenv "PI_STARTUP_PROFILE" "on")
(check-true (procedure? (pi-startup-timer "test")))
(unsetenv "PI_STARTUP_PROFILE")

(check-report)

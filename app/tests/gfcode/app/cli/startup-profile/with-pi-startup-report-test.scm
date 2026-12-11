;; with-pi-startup-report
;; 在本次启动中收集阶段耗时供 TUI 显示。
;;
;; 语法
;; ----
;; (with-pi-startup-report run)
;;
;; 参数
;; ----
;; run : procedure，接收报告读取过程或 #f。
;;
;; 返回值
;; ----
;; 返回 run 的结果。开启 PI_STARTUP_TIME 时报告按阶段完成顺序排列。

(import (liii check) (liii os) (liii string) (gfcode app cli startup-profile))
(check-set-mode! 'report-failed)
(unsetenv "PI_STARTUP_TIME")
(unsetenv "PI_STARTUP_PROFILE")
(check (with-pi-startup-report (lambda (report) report)) => #f)
(putenv "PI_STARTUP_TIME" " YES ")
(with-pi-startup-report
  (lambda (report)
    (check (report) => '())
    (pi-startup-phase "first" (lambda () 42))
    (pi-startup-phase "second" (lambda () 42))
    (check (length (report)) => 2)
    (check-true (string-starts? (car (report)) "first: "))
    (check-true (string-starts? (cadr (report)) "second: "))
  ) ;lambda
) ;with-pi-startup-report
(check (with-pi-startup-report (lambda (report) (report))) => '())
(unsetenv "PI_STARTUP_TIME")

(check-report)

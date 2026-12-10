;; pi-guard-disabled?
;; 查询进程级 --no-guard 开关是否已置位。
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
;; 已调用 pi-disable-guard! 时返回 #t，否则返回 #f。

(import (scheme base)
  (liii check)
  (liii pi code core extensions discovery)
) ;import

(check-set-mode! 'report-failed)

;; 初始为 #f；pi-disable-guard! 置位后为 #t。
(check-false (pi-guard-disabled?))
(pi-disable-guard!)
(check-true (pi-guard-disabled?))

(check-report)

;; null-device?
;; 判断路径字符串是否指向空设备（/dev/null 或 Windows 的 nul）。
;;
;; 语法
;; ----
;; (null-device? s)
;;
;; 参数
;; ----
;; s : any?
;; 通常为字符串。
;;
;; 返回值
;; ----
;; boolean?
;; #t 表示空设备；非字符串返回 #f。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(check (null-device? "/dev/null") => #t)
(check (null-device? "/DEV/NULL") => #t)
(check (null-device? "a.txt") => #f)
(check (null-device? 42) => #f)
(check (null-device? #f) => #f)

(check-report)

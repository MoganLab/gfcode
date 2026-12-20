;; own-number->string
;; 将非负整数转换为十进制字符串。
;;
;; 语法
;; ----
;; (own-number->string n)
;;
;; 参数
;; ----
;; n：非负整数。
;;
;; 返回值
;; ----
;; 十进制数字字符串。

(import (scheme base) (liii check) (gfcode view diff-list))
(check-set-mode! 'report-failed)

(check (own-number->string 0) => "0")
(check (own-number->string 7) => "7")
(check (own-number->string 42) => "42")
(check (own-number->string 12345) => "12345")
(check (own-number->string 1000) => "1000")

(check-report)

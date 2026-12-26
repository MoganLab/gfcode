;; glob-metachar?
;; 判断字符是否为 glob 元字符（* ? [）。
;;
;; 语法
;; ----
;; (glob-metachar? c) -> boolean?
;;
;; 参数
;; ----
;; c : char?
;; 待判定的字符。
;;
;; 返回值
;; ------
;; c 为 * ? 或 [ 时返回 #t。

(import (scheme base) (liii check) (liii gfsh glob))
(check-set-mode! 'report-failed)

(check-true (glob-metachar? #\*))
(check-true (glob-metachar? #\?))
(check-true (glob-metachar? #\[))
(check-false (glob-metachar? #\]))
(check-false (glob-metachar? #\a))
(check-false (glob-metachar? #\/))

(check-report)

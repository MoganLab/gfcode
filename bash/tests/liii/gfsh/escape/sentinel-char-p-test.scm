;; sentinel-char?
;; 判定字符是否为转义哨兵（U+0001 / U+0002）。
;;
;; 语法
;; ----
;; (sentinel-char? c)
;;
;; 参数
;; ----
;; c : char?
;; 待判定字符。
;;
;; 返回值
;; -----
;; boolean?
;; U+0001（\$）、U+0002（\~）与 U+0003..U+0006（glob 元字符）
;; 返回 #t，其余字符返回 #f。

(import (scheme base) (liii check) (liii gfsh escape))

(check-set-mode! 'report-failed)

(check (sentinel-char? #\x0001) => #t)
(check (sentinel-char? #\x0002) => #t)
(check (sentinel-char? #\x0003) => #t)
(check (sentinel-char? #\x0004) => #t)
(check (sentinel-char? #\x0005) => #t)
(check (sentinel-char? #\x0006) => #t)
(check (sentinel-char? #\$) => #f)
(check (sentinel-char? #\~) => #f)
(check (sentinel-char? #\a) => #f)

(check-report)

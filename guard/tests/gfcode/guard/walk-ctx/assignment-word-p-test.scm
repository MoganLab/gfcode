;; assignment-word?
;; 判断字符串是否是合法的 VAR=value 形式的赋值词。
;;
;; 语法
;; ----
;; (assignment-word? word)
;;
;; 参数
;; ----
;; word : any?
;; 通常为字符串。
;;
;; 返回值
;; ----
;; boolean?
;; #t 表示形如 VAR=val（VAR 以字母或下划线开头，含字母/数字/下划线）；
;; 非字符串或无 = 返回 #f。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(check (assignment-word? "FOO=bar") => #t)
(check (assignment-word? "_PRIV=1") => #t)
(check (assignment-word? "A1=x2") => #t)
;; 没有 = 不是赋值词。
(check (assignment-word? "FOO") => #f)
;; 以数字开头不是合法变量名。
(check (assignment-word? "1FOO=bar") => #f)
;; 单独 = 不是赋值词。
(check (assignment-word? "=bar") => #f)
(check (assignment-word? 42) => #f)
(check (assignment-word? "") => #f)

(check-report)

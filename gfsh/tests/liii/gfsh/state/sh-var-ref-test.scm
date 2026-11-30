;; sh-var-ref
;; 读取环境变量或局部变量。
;;
;; 语法
;; ----
;; (sh-var-ref key)
;;
;; 参数
;; ----
;; key : string?
;; 变量名称。
;;
;; 返回值
;; -----
;; string?
;; 变量的值；若未设置返回空字符串。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

(sh-var-set! "GFSH_EXISTING" "exist")
(check (sh-var-ref "GFSH_EXISTING") => "exist")
(check (sh-var-ref "GFSH_NON_EXISTING_12345") => "")
;; 非字符串 key：可读 value-error 而非底层 get-environment-variable 错误
(check-catch 'value-error (sh-var-ref 42))

(check-report)

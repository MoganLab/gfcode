;; sh-var-set!
;; 设置环境变量或局部变量。
;;
;; 语法
;; ----
;; (sh-var-set! key val)
;;
;; 参数
;; ----
;; key : string?
;; 变量名称。
;; val : string?
;; 变量值。
;;
;; 返回值
;; -----
;; unspecified

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

(sh-var-set! "GFSH_TEST_KEY" "hello_val")
(check (sh-var-ref "GFSH_TEST_KEY") => "hello_val")

;; 输入校验：非法变量名/非字符串值抛可读 value-error，不得透传 putenv
(check-catch 'value-error (sh-var-set! "BAD=KEY" "v"))
(check-catch 'value-error (sh-var-set! "9BAD" "v"))
(check-catch 'value-error (sh-var-set! "" "v"))
(check-catch 'value-error (sh-var-set! "OK" 42))
(check-catch 'value-error (sh-var-set! 42 "v"))
;; 合法边界：下划线开头、含数字
(sh-var-set! "_OK2" "v")
(check (sh-var-ref "_OK2") => "v")

(check-report)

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
;; 变量的值；若未设置则抛出 value-error，已设置为空字符串时正常返回空字符串。
;; 未设置时的错误信息为 "gfsh: KEY: unbound variable"，不包含行号。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

(sh-var-set! "GFSH_EXISTING" "exist")
(check (sh-var-ref "GFSH_EXISTING") => "exist")
(sh-var-set! "GFSH_EMPTY" "")
(check (sh-var-ref "GFSH_EMPTY") => "")
(check-catch 'value-error (sh-var-ref "GFSH_NON_EXISTING_12345"))
(let ((msg
        (guard
          (e (#t (if (error-object? e) (error-object-message e) e)))
          (sh-var-ref "GFSH_NON_EXISTING_12345")
          #f
        ) ;guard
      ) ;msg
     ) ;
  (check msg => "gfsh: GFSH_NON_EXISTING_12345: unbound variable")
) ;let
;; 非字符串 key：可读 value-error 而非底层 get-environment-variable 错误
(check-catch 'value-error (sh-var-ref 42))

(check-report)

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

;; $? 特殊参数：取上一条命令退出码，不走 getenv（环境里无此变量）。
;; 默认 0；sh-set-last-status! 设置后 sh-var-ref "?" 返回其字符串形式。
(sh-set-last-status! 0)
(check (sh-var-ref "?") => "0")
(sh-set-last-status! 1)
(check (sh-var-ref "?") => "1")
(sh-set-last-status! 127)
(check (sh-var-ref "?") => "127")
;; 退出码按 mod 256 归一化（bash 语义：256->0、257->1）
(sh-set-last-status! 256)
(check (sh-var-ref "?") => "0")
(sh-set-last-status! 257)
(check (sh-var-ref "?") => "1")
(sh-set-last-status! 0)

(check-report)

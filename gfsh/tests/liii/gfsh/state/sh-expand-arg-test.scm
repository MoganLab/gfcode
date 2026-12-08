;; sh-expand-arg
;; 展开变量引用、字符串拼接与命令替换。
;;
;; 语法
;; ----
;; (sh-expand-arg arg eval-cmd-proc)
;;
;; 参数
;; ----
;; arg : any?
;; 参数 AST 节点。
;; eval-cmd-proc : procedure?
;; 执行内部命令替换的回调。
;;
;; 返回值
;; -----
;; string?
;; 展开后的字符串；引用未定义变量时抛出 value-error，错误信息为
;; "gfsh: KEY: unbound variable"。

(import (scheme base) (liii check) (liii gfsh state))

(check-set-mode! 'report-failed)

(sh-var-set! "USER_DIR" "home")
(sh-var-set! "USER_NAME" "alice")

;; 展开 sh-ref
(check (sh-expand-arg '(sh-ref "USER_DIR") (lambda (cmd) "")) => "home")

;; 展开 sh-concat
(check (sh-expand-arg '(sh-concat "/"
                         (sh-ref "USER_DIR")
                         "/"
                         (sh-ref "USER_NAME"))
         (lambda (cmd) "")
       ) ;sh-expand-arg
  =>
  "/home/alice"
) ;check

;; 展开普通字符串
(check (sh-expand-arg "plain_text" (lambda (cmd) "")) => "plain_text")

;; 未定义变量在展开阶段直接报错，不能静默变为空字符串
(check-catch 'value-error
  (sh-expand-arg '(sh-ref "GFSH_UNDEFINED_ARG_12345") (lambda (cmd) ""))
) ;check-catch

(check-report)

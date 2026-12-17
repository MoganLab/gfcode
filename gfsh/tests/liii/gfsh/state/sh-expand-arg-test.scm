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
;; "gfsh: KEY: unbound variable"。进程替换节点 (sh-proc-in ...) 依赖
;; OS 的 /dev/fd 或命名管道，自求值模式无法模拟，抛 value-error
;; "gfsh: 进程替换 <(...) 需在真实 shell 下执行（自求值模式不支持），..."
;; 并提示改写为临时文件方案。

(import (scheme base) (liii check) (liii os) (liii gfsh state))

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

;; sh-tilde 展开为平台 home 变量：Windows 取 USERPROFILE，其它取 HOME
;; 解析阶段只标记 (sh-tilde)，执行阶段在此按平台取值。
(let* ((var (if (os-windows?) "USERPROFILE" "HOME"))
       (orig (getenv var))
       (orig-home (getenv "HOME"))
       (tilde-home (if (os-windows?) "C:\\gfsh-tilde-home" "/tmp/gfsh-tilde-home"))
      ) ;
  (putenv var tilde-home)
  (check (sh-expand-arg '(sh-tilde) (lambda (cmd) "")) => tilde-home)
  (check (sh-expand-arg '(sh-concat (sh-tilde) "/git") (lambda (cmd) ""))
    =>
    (string-append tilde-home "/git")
  ) ;check
  ;; Windows 上没有 HOME 时 ~ 仍可用（USERPROFILE 兜底）
  (when (os-windows?)
    (unsetenv "HOME")
    (check (sh-expand-arg '(sh-tilde) (lambda (cmd) "")) => tilde-home)
  ) ;when
  ;; home 变量未设置/为空时报可读 value-error
  (putenv var "")
  (unsetenv "HOME")
  (check-catch 'value-error (sh-expand-arg '(sh-tilde) (lambda (cmd) "")))
  ;; 恢复原值：原未设置则 unsetenv，避免残留空串污染后续测试
  (if orig (putenv var orig) (unsetenv var))
  (if orig-home (putenv "HOME" orig-home) (unsetenv "HOME"))
) ;let*

;; 进程替换 <(...) 节点：自求值模式无法模拟 /dev/fd，报可读 value-error
(check-catch 'value-error
  (sh-expand-arg '(sh-proc-in (echo "a")) (lambda (cmd) ""))
) ;check-catch
(check-catch 'value-error
  (sh-expand-arg '(sh-concat (sh-proc-in (echo "a")) "x") (lambda (cmd) ""))
) ;check-catch

(check-report)

;; run-gfsh-cli-safely
;; 执行 gf sh 命令，并将运行时异常转换为简洁错误与退出码。
;;
;; 语法
;; ----
;; (run-gfsh-cli-safely args)
;;
;; 参数
;; ----
;; args : list?
;; 命令行参数字符串列表。
;;
;; 返回值
;; ------
;; integer?
;; 成功时返回命令退出码，发生异常时返回 1，不向调用方抛出异常。
;; Windows 上执行前补齐 HOME（取 USERPROFILE，已有非空值不覆盖），
;; 保证 gf pi bash 工具直调本入口时 $HOME 同样可用。

(import (scheme base) (liii check) (liii os) (liii gfsh tool))

(check-set-mode! 'report-failed)

(check (run-gfsh-cli-safely '("-c" "true")) => 0)
(check (run-gfsh-cli-safely '("-c" "echo \"$GFSH_TEST_UNBOUND_VARIABLE\""))
  =>
  1
) ;check

(define (run-stderr args)
  (let ((saved *stderr*) (code #f))
    (dynamic-wind (lambda () (set! *stderr* (open-output-string)))
      (lambda ()
        (set! code (run-gfsh-cli-safely args))
        (cons code (get-output-string *stderr*))
      ) ;lambda
      (lambda () (set! *stderr* saved))
    ) ;dynamic-wind
  ) ;let
) ;define

(when (os-windows?)
  (check (run-stderr '("-c" "echo tst > /tmp/test.txt"))
    =>
    '(1
      . "gfsh: redirect target: MSYS-style path not supported: \"/tmp/test.txt\"\nTry:\necho tst > $TMP/test.txt\n")
  ) ;check
) ;when

;; Windows：直调本入口（gf pi bash 工具路径）同样补齐 HOME
(when (os-windows?)
  (let ((old-home (getenv "HOME")) (old-profile (getenv "USERPROFILE")))
    (unsetenv "HOME")
    (putenv "USERPROFILE" "C:\\gfsh-safely-probe")
    (check (run-gfsh-cli-safely '("-c" "true")) => 0)
    (check (getenv "HOME") => "C:\\gfsh-safely-probe")
    (if old-home (putenv "HOME" old-home) (unsetenv "HOME"))
    (if old-profile (putenv "USERPROFILE" old-profile) (unsetenv "USERPROFILE"))
  ) ;let
) ;when

(check-report)

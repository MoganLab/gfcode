;; sh-stem-eval 波浪号命令头
;; ~/path/tool 形式的命令头展开 tilde 后按外部命令派生（简单命令、
;; 管道成员、后台与重定向组合）；$VAR/$(...) 动态命令头报可读 value-error。
;;
;; 语法
;; ----
;; (sh-stem-eval stem)
;;
;; 参数
;; ----
;; stem : pair?
;; 待执行的 sh-stem AST（此处命令头为 (sh-concat (sh-tilde) ...) 等节点）。
;;
;; 返回值
;; ----
;; integer?
;; 退出码。波浪号头展开为存在的可执行文件时返回其退出码；
;; $VAR/$(...) 作命令头抛 value-error（gfsh: 动态命令名不支持...）。

(import (scheme base)
  (scheme file)
  (liii check)
  (liii os)
  (liii path)
  (liii string)
  (liii path)
  (liii shutil)
  (liii tempfile)
  (liii gfsh eval)
  (liii gfsh parser)
) ;import
(check-set-mode! 'report-failed)

;; 平台自带的稳定可执行文件：Windows 用 cmd.exe，POSIX 用 /bin/sh。
;; 把 home 环境变量指向其所在目录，~/cmd.exe /c exit 0（或 ~/sh -c true）
;; 即成为可执行的波浪号头命令，不依赖真实 home 内容。

(define home-var (if (os-windows?) "USERPROFILE" "HOME"))

(define saved-home (getenv home-var))

;; Windows 上 /c 与其后命令必须是单个参数（cmd.exe 命令行约定）

(define tilde-cmd (if (os-windows?) "~/cmd.exe \"/c exit 0\"" "~/sh -c true"))

(with-temp-dir
  (lambda (dir)
    (let* ((source-exe (if (os-windows?) "C:\\Windows\\System32\\cmd.exe" (which "sh")))
           (local-name (if (os-windows?) "cmd.exe" "sh"))
           (local-exe (path->string (path-join dir local-name)))
           (out (string-append dir "/tilde-head-out.txt"))
          ) ;
      (path-write-bytes (path local-exe) (path-read-bytes (path source-exe)))
      (unless (os-windows?)
        (os-call (string-append "chmod +x \"" local-exe "\""))
      ) ;unless
      (dynamic-wind (lambda () (putenv home-var dir))
        (lambda ()
          ;; 简单命令：tilde 头展开后按外部命令派生
          (check (sh-stem-eval (bash->sh-stem tilde-cmd)) => 0)
          ;; 管道成员
          (check (sh-stem-eval (bash->sh-stem (string-append tilde-cmd " | true"))) => 0)
          ;; 重定向 + 命令链
          (check (sh-stem-eval (bash->sh-stem (string-append tilde-cmd " > \"" out "\" && true"))
                 ) ;sh-stem-eval
            =>
            0
          ) ;check
          ;; 后台派生：立即返回 0
          (check (sh-stem-eval (bash->sh-stem (string-append tilde-cmd " &"))) => 0)
          ;; 参数位的 ~ 同样展开（echo 内建）
          (check (sh-stem-eval (bash->sh-stem "echo ~/x")) => 0)

          ;; 动态命令头：可读 value-error，而非 symbol->string 的模板占位符 type-error
          (check-catch 'value-error
            (sh-stem-eval (bash->sh-stem "$NO_SUCH_CMD_VAR --version"))
          ) ;check-catch
          (check-catch 'value-error (sh-stem-eval (bash->sh-stem "$(echo true)")))
          ;; 混合动态头（~/$VAR/tool）同样拒绝
          (check-catch 'value-error
            (sh-stem-eval '((sh-concat (sh-tilde)
                              "/"
                              (sh-ref "NO_SUCH_BIN_VAR")
                              "/tool")))
          ) ;check-catch
        ) ;lambda
        (lambda () (if saved-home (putenv home-var saved-home) (unsetenv home-var)))
      ) ;dynamic-wind
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)

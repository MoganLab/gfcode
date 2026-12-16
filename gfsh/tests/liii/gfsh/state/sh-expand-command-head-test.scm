;; sh-expand-command-head
;; 波浪号命令头展开为可执行文件路径；Windows 上统一为原生 \ 分隔。
;;
;; 语法
;; ----
;; (sh-expand-command-head op eval-cmd-proc)
;;
;; 参数
;; ----
;; op : pair?
;; 命令头展开节点（(sh-tilde) 或含 sh-tilde 的 sh-concat）。
;; eval-cmd-proc : procedure?
;; 命令替换回调（波浪号头不含命令替换，传哑回调即可）。
;;
;; 返回值
;; ----
;; string?
;; 展开后的路径。Windows 上混合分隔符（home 的 \ + 词面 /rest 的 /）
;; 经 path 规范化为全 \，避免 subprocess 命令引号逻辑误判；
;; 非 Windows 原样返回展开结果。

(import (scheme base) (liii check) (liii os) (liii string) (liii gfsh state))

(check-set-mode! 'report-failed)

(define home-var (if (os-windows?) "USERPROFILE" "HOME"))

(define saved-home (getenv home-var))

(define base (if (os-windows?) "C:\\gfsh-head-home" "/home/tester"))

(putenv home-var base)

(let ((expanded (sh-expand-command-head '(sh-concat (sh-tilde) "/bin/gf") (lambda (c) ""))
      ) ;expanded
     ) ;
  (if (os-windows?)
    (begin
      (check expanded => "C:\\gfsh-head-home\\bin\\gf")
      (check (string-index expanded #\/) => #f)
    ) ;begin
    (check expanded => "/home/tester/bin/gf")
  ) ;if
) ;let

;; 裸 ~ 展开为 home 本身
(check (sh-expand-command-head '(sh-tilde) (lambda (c) "")) => base)

(if saved-home (putenv home-var saved-home) (unsetenv home-var))

(check-report)

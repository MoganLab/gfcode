;; sh-guard-canonical-command
;; 规范化命令路径、大小写和 Windows 可执行后缀。
;;
;; 语法
;; ----
;; (sh-guard-canonical-command name)
;;
;; 参数
;; ----
;; name : string? | symbol?
;; 原始命令名。
;;
;; 返回值
;; ----
;; string?
;; 返回规范化命令名。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!
(import (scheme base) (liii check) (gfcode guard policy))
(check-set-mode! 'report-failed)
(check (sh-guard-canonical-command 'git) => "git")

(check-report)

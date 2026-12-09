;; sh-guard-user-policy-path
;; 返回用户全局 Guard 配置文件路径。
;;
;; 语法
;; ----
;; (sh-guard-user-policy-path)
;;
;; 参数
;; ----
;; 参数见语法；路径函数只接收其声明的 cwd 或无参数。
;;
;; 返回值
;; ----
;; any?
;; 返回策略快照或配置路径字符串。
;;
(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (gfcode guard config) (gfcode guard types))
(check-set-mode! 'report-failed)

(check (string? (sh-guard-user-policy-path)) => #t)

(check-report)

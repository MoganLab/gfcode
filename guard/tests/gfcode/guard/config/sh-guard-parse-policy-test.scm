;; sh-guard-parse-policy
;; 接收 JSON 对象并构造已校验的策略。
;;
;; 语法
;; ----
;; (sh-guard-parse-policy json)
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

(import (scheme base)
  (liii check)
  (gfcode guard config)
  (gfcode guard types)
  (liii json)
) ;import
(check-set-mode! 'report-failed)

(check (sh-guard-policy? (sh-guard-parse-policy (string->json "{\"rules\":[]}")))
  =>
  #t
) ;check

(check-report)

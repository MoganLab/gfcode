;; sh-guard-match-invocations
;; 返回命令调用命中的全部 violation 记录。
;;
;; 语法
;; ----
;; (sh-guard-match-invocations invocations policy)
;;
;; 参数
;; ----
;; invocations : list?
;; walker 输出的命令调用。
;;
;; policy : sh-guard-policy?
;; 当前策略。
;;
;; 返回值
;; ----
;; list?
;; 返回全部规则命中记录。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!
(import (scheme base) (liii check) (gfcode guard policy) (gfcode guard types))
(check-set-mode! 'report-failed)

(define policy (make-sh-guard-policy '() #f))
(check (sh-guard-match-invocations '() policy) => '())

(check-report)

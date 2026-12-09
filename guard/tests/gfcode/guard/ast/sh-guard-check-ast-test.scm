;; sh-guard-check-ast
;; 组合 walker 和 policy，返回一次 AST 检查的最终决策。
;;
;; 语法
;; ----
;; (sh-guard-check-ast ast cwd policy)
;;
;; 参数
;; ----
;; ast : pair?
;; sh-stem 语法树。
;;
;; cwd : string?
;; 分析工作目录。
;;
;; policy : sh-guard-policy?
;; 当前策略。
;;
;; 返回值
;; ----
;; sh-guard-decision?
;; 返回 allow 或 block 决策。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii gfsh parser)
  (gfcode guard ast)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)

(define policy (make-sh-guard-policy '() #f))
(check (sh-guard-decision-effect (sh-guard-check-ast (bash->sh-stem "echo ok") "." policy)
       ) ;sh-guard-decision-effect
  =>
  'allow
) ;check

(check-report)

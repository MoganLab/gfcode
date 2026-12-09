;; sh-guard-decision-reason
;; 从最终决策提取用于工具错误的 block 原因。
;;
;; 语法
;; ----
;; (sh-guard-decision-reason decision)
;;
;; 参数
;; ----
;; decision : sh-guard-decision?
;; 最终决策。
;;
;; 返回值
;; ----
;; string?
;; 返回首条生效 block 命中的原因。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (gfcode guard tool-adapter)
  (gfcode guard types)
) ;import
(check-set-mode! 'report-failed)
(check (sh-guard-decision-reason (make-sh-guard-block "blocked")) => "blocked")

(check-report)

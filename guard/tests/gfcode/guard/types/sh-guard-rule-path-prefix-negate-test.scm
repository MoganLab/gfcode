;; sh-guard-rule-path-prefix-negate
;; Guard 核心数据结构的构造、谓词或字段访问测试。
;;
;; 语法
;; ----
;; (sh-guard-rule-path-prefix-negate rule)
;;
;; 参数
;; ----
;; rule : sh-guard-rule?
;; 已校验的规则记录。
;;
;; 返回值
;; ----
;; boolean?
;; #t 表示写目标不在 path-prefix 内才命中；配置缺省时为 #f。

(set! *load-path*
  (append (list "." ".." "../.." "../../.." "../../../.." "../../../../..")
    *load-path*
  ) ;append
) ;set!

(import (scheme base) (liii check) (gfcode guard types))
(check-set-mode! 'report-failed)

(define value
  (make-sh-guard-rule "id"
    'block
    7
    #f
    #f
    #f
    '()
    '()
    "block"
    "reason"
    "edit"
    "."
    #t
  ) ;make-sh-guard-rule
) ;define
(check (sh-guard-rule-path-prefix-negate value) => #t)

(check-report)

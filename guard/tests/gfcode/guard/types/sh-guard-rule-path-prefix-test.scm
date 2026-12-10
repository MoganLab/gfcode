;; sh-guard-rule-path-prefix
;; Guard 核心数据结构的构造、谓词或字段访问测试。
;;
;; 语法
;; ----
;; (sh-guard-rule-path-prefix rule)
;;
;; 参数
;; ----
;; rule : sh-guard-rule?
;; 已校验的规则记录。
;;
;; 返回值
;; ----
;; string? 或 #f
;; 写目标路径前缀；#f 表示规则不限制路径。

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
(check (sh-guard-rule-path-prefix value) => ".")

(check-report)

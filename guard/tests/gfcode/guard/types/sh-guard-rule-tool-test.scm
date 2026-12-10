;; sh-guard-rule-tool
;; Guard 核心数据结构的构造、谓词或字段访问测试。
;;
;; 语法
;; ----
;; (sh-guard-rule-tool rule)
;;
;; 参数
;; ----
;; rule : sh-guard-rule?
;; 已校验的规则记录。
;;
;; 返回值
;; ----
;; string?
;; 规则作用的工具名，如 "bash" / "edit" / "write"；配置缺省时为 "bash"。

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
    "git"
    #f
    "reset"
    '("--hard")
    '("--help")
    "block"
    "reason"
    "edit"
    #f
    #f
  ) ;make-sh-guard-rule
) ;define
(check (sh-guard-rule-tool value) => "edit")

(check-report)

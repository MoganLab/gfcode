;; make-sh-guard-rule
;; Guard 核心数据结构的构造、谓词或字段访问测试。
;;
;; 语法
;; ----
;; (make-sh-guard-rule id effect priority command args subcommand required-options forbidden-options dynamic-args reason tool path-prefix path-prefix-negate)
;;
;; 参数
;; ----
;; obj : any?
;; 谓词接收待检查对象；构造器和访问器参数见语法。
;;
;; 返回值
;; ----
;; any?
;; 返回布尔值、字段值或新记录。
;;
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
    "bash"
    #f
    #f
  ) ;make-sh-guard-rule
) ;define
(check (sh-guard-rule? value) => #t)

(check-report)

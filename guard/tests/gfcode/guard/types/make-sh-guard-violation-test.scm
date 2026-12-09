;; make-sh-guard-violation
;; Guard 核心数据结构的构造、谓词或字段访问测试。
;;
;; 语法
;; ----
;; (make-sh-guard-violation rule-id effect priority reason command dynamic?)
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
  (make-sh-guard-violation "id" 'block 7 "reason" "git reset --hard" #t)
) ;define
(check (sh-guard-violation? value) => #t)

(check-report)

;; sh-guard-permission-kind
;; Guard 核心数据结构的构造、谓词或字段访问测试。
;;
;; 语法
;; ----
;; (sh-guard-permission-kind permission)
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
(import (scheme base) (liii check) (gfcode guard types))
(check-set-mode! 'report-failed)

(define value (make-sh-guard-permission 'write "a.txt")) ;define
(check (sh-guard-permission-kind value) => 'write)

(check-report)

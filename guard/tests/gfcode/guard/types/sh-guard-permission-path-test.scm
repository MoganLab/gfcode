;; sh-guard-permission-path
;; Guard 核心数据结构的构造、谓词或字段访问测试。
;;
;; 语法
;; ----
;; (sh-guard-permission-path permission)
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

(check (sh-guard-permission-path (make-sh-guard-permission 'write "a.txt"))
  =>
  "a.txt"
) ;check
(check (sh-guard-permission-path (make-sh-guard-permission 'write 'unknown-write-target)
       ) ;sh-guard-permission-path
  =>
  'unknown-write-target
) ;check

(check-report)

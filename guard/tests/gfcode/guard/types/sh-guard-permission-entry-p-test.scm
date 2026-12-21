;; sh-guard-permission-entry?
;; 读取写权限记录的目录项变更标记：#t 表示该权限是 mv 源等目录项变更，
;; 不应跟随最终符号链接，由 policy 按词法路径裁决。
;;
;; 语法
;; ----
;; (sh-guard-permission-entry? permission)
;;
;; 参数
;; ----
;; permission : sh-guard-permission?
;; make-sh-guard-permission 构造的记录。
;;
;; 返回值
;; ----
;; boolean?
;; 构造时传入的 entry? 字段值。

(import (scheme base) (liii check) (gfcode guard types))
(check-set-mode! 'report-failed)

(check (sh-guard-permission-entry? (make-sh-guard-permission 'write "a.txt" #t))
  =>
  #t
) ;check

(check (sh-guard-permission-entry? (make-sh-guard-permission 'write "a.txt" #f))
  =>
  #f
) ;check

(check (sh-guard-permission-entry? (make-sh-guard-permission 'write 'unknown-write-target #f)
       ) ;sh-guard-permission-entry?
  =>
  #f
) ;check

(check-report)

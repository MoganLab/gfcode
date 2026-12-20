;; unknown-write-target
;; 写目标无法静态确定时的标记值，与 #f（无写操作）区分。
;;
;; 语法
;; ----
;; unknown-write-target
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; symbol?
;; 固定为符号 'unknown-write-target，policy 据此 fail-closed。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(check (eq? unknown-write-target 'unknown-write-target) => #t)
(check (symbol? unknown-write-target) => #t)

(check-report)

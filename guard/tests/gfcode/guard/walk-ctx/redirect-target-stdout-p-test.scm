;; redirect-target-stdout?
;; 判断重定向目标是否表示合并到 stdout（2>&1 语义）。
;;
;; 语法
;; ----
;; (redirect-target-stdout? target)
;;
;; 参数
;; ----
;; target : any?
;; 重定向目标节点，可能是符号 'stdout 或字面 ''stdout。
;;
;; 返回值
;; ----
;; boolean?
;; #t 表示目标为 stdout 合并，不产生文件写目标。

(import (scheme base) (liii check) (gfcode guard walk-ctx))
(check-set-mode! 'report-failed)

(check (redirect-target-stdout? 'stdout) => #t)
(check (redirect-target-stdout? ''stdout) => #t)
(check (redirect-target-stdout? "file.txt") => #f)
(check (redirect-target-stdout? #f) => #f)

(check-report)

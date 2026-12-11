;; completion-needs-quotes?
;; 判断路径值在补全文本中是否需要引号。
;;
;; 语法
;; ----
;; (completion-needs-quotes? value)
;;
;; 参数
;; ----
;; value : string? 原始路径。
;;
;; 返回值
;; ----
;; boolean? 空白或中文分隔标点需要引号。

(import (scheme base) (liii check) (gfcode app interactive completion-context))
(check-set-mode! 'report-failed)
(check (completion-needs-quotes? "有 空格") => #t)
(check (completion-needs-quotes? "看：图") => #t)
(check (completion-needs-quotes? "目录/[slug]/") => #f)

(check-report)

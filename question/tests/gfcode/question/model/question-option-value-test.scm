;; question-option-value
;; 读取选项的值字段。
;;
;; 语法
;; ----
;; (question-option-value option)
;;
;; 参数
;; ----
;; option
;; :
;; question-option?
;; 选项记录。
;;
;; 返回值
;; ----
;; string?
;; 选项的 value。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)
(check (question-option-value (make-question-option "val" "lab" #f)) => "val")

(check-report)

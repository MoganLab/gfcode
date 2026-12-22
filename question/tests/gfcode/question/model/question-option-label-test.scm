;; question-option-label
;; 读取选项的显示标签。
;;
;; 语法
;; ----
;; (question-option-label option)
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
;; 选项的 label。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)
(check (question-option-label (make-question-option "val" "lab" #f)) => "lab")

(check-report)

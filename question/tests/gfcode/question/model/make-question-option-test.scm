;; make-question-option
;; 构造题目选项记录。
;;
;; 语法
;; ----
;; (make-question-option value label description)
;;
;; 参数
;; ----
;; value
;; :
;; string
;; 选项值。
;; label : string
;; 显示文本。
;; description : string 或 #f
;; 可选说明。
;;
;; 返回值
;; ----
;; question-option?
;; 新建的选项记录。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(let ((o (make-question-option "v" "Label" "desc")))
  (check-true (question-option? o))
  (check (question-option-value o) => "v")
  (check (question-option-label o) => "Label")
  (check (question-option-description o) => "desc")
) ;let

(check-report)

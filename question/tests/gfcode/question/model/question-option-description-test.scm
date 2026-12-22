;; question-option-description
;; 读取选项的说明文本。
;;
;; 语法
;; ----
;; (question-option-description option)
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
;; 或
;; #f
;; 选项的 description；未提供时为 #f。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(check (question-option-description (make-question-option "v" "l" "d")) => "d")
(check (question-option-description (make-question-option "v" "l" #f)) => #f)

(check-report)

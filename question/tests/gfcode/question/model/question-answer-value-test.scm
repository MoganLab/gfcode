;; question-answer-value
;; 读取答案的值。
;;
;; 语法
;; ----
;; (question-answer-value a)
;;
;; 参数
;; ----
;; a
;; :
;; question-answer?
;; 答案记录。
;;
;; 返回值
;; ----
;; string?
;; 选项 value 或自定义文本。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define choice (make-question-answer "scope" "full" "Full" #f 1))
(check (question-answer-value choice) => "full")

(check-report)

;; question-answer-was-custom?
;; 判断答案是否为自定义文本。
;;
;; 语法
;; ----
;; (question-answer-was-custom? a)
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
;; boolean?
;; 自定义答案返回 #t，选项答案返回 #f。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define custom (make-question-answer "note" "hi" "hi" #t #f))

(define choice (make-question-answer "scope" "full" "Full" #f 1))

(check-true (question-answer-was-custom? custom))
(check-false (question-answer-was-custom? choice))

(check-report)

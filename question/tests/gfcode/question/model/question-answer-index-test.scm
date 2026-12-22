;; question-answer-index
;; 读取选项答案的 1 起始序号。
;;
;; 语法
;; ----
;; (question-answer-index a)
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
;; integer?
;; 或
;; #f
;; 选项答案的序号；自定义答案返回 #f。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define custom (make-question-answer "note" "hi" "hi" #t #f))

(define choice (make-question-answer "scope" "full" "Full" #f 1))

(check (question-answer-index choice) => 1)
(check (question-answer-index custom) => #f)

(check-report)

;; question-answer-id
;; 读取答案的题目 id。
;;
;; 语法
;; ----
;; (question-answer-id a)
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
;; 答案对应的题目 id。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define choice (make-question-answer "scope" "full" "Full" #f 1))
(check (question-answer-id choice) => "scope")

(check-report)

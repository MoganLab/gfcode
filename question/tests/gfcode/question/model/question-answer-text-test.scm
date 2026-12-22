;; question-answer-text
;; 格式化答案的文本摘要。
;;
;; 语法
;; ----
;; (question-answer-text a)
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
;; 形如 "id: value" 的字符串。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define choice (make-question-answer "scope" "full" "Full" #f 1))
(check (question-answer-text choice) => "scope: full")

(check-report)

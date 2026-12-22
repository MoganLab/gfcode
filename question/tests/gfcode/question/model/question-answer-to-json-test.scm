;; question-answer->json
;; 将答案记录转换为兼容的 JSON/alist。
;;
;; 语法
;; ----
;; (question-answer->json a)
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
;; alist
;; 含 id、value、label、wasCustom 的 alist；选项答案额外带 index，自定义答案不带 index。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define custom (make-question-answer "note" "hi" "hi" #t #f))

(define choice (make-question-answer "scope" "full" "Full" #f 1))

(let ((cj (question-answer->json choice)) (uj (question-answer->json custom)))
  (check (json-ref cj "wasCustom") => #f)
  (check (json-ref cj "index") => 1)
  (check (json-ref uj "wasCustom") => #t)
  (check (json-ref uj "index") => '())
) ;let

(check-report)

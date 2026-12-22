;; question-label
;; 读取题目的标签页标题。
;;
;; 语法
;; ----
;; (question-label q)
;;
;; 参数
;; ----
;; q
;; :
;; question?
;; 题目记录。
;;
;; 返回值
;; ----
;; string?
;; 规范化后的标签，缺省为 Q1、Q2 等。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define q1
  (question-from-json (string->json "{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"value\":\"full\",\"label\":\"Full\",\"description\":\"All files\"}]}"
                      ) ;string->json
    0
  ) ;question-from-json
) ;define
(check (question-label q1) => "Q1")

(check-report)

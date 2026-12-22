;; questions->json
;; 将题目记录向量批量转换为规范化 JSON 向量。
;;
;; 语法
;; ----
;; (questions->json questions)
;;
;; 参数
;; ----
;; questions
;; :
;; vector?
;; 元素为 question? 的向量。
;;
;; 返回值
;; ----
;; vector?
;; 元素为 question->json 结果的向量，空向量原样返回空向量。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define q1
  (question-from-json (string->json "{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"value\":\"full\",\"label\":\"Full\",\"description\":\"All files\"}]}"
                      ) ;string->json
    0
  ) ;question-from-json
) ;define

(let ((out (questions->json (vector q1))))
  (check (= (vector-length out) 1) => #t)
  (check (json-ref (vector-ref out 0) "label") => "Q1")
) ;let
(check (questions->json #()) => #())

(check-report)

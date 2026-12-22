;; question-options
;; 读取题目的选项向量。
;;
;; 语法
;; ----
;; (question-options q)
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
;; vector?
;; 元素为 question-option? 的向量。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define q1
  (question-from-json (string->json "{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"value\":\"full\",\"label\":\"Full\",\"description\":\"All files\"}]}"
                      ) ;string->json
    0
  ) ;question-from-json
) ;define
(check (vector-length (question-options q1)) => 1)

(check-report)

;; question-prompt
;; 读取题目的题干。
;;
;; 语法
;; ----
;; (question-prompt q)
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
;; 题目的 prompt。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define q1
  (question-from-json (string->json "{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"value\":\"full\",\"label\":\"Full\",\"description\":\"All files\"}]}"
                      ) ;string->json
    0
  ) ;question-from-json
) ;define
(check (question-prompt q1) => "Scope?")

(check-report)

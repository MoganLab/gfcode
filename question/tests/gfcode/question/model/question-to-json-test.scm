;; question->json
;; 将题目记录转换回兼容的规范化 JSON/alist。
;;
;; 语法
;; ----
;; (question->json q)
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
;; alist
;; 含字符串键 id、prompt、label、options、allowOther 的对象。

;; allowOther
;; 编码为符号
;; true/false；选项仅在
;; description
;; 非空时包含
;; description。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define q1
  (question-from-json (string->json "{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"value\":\"full\",\"label\":\"Full\",\"description\":\"All files\"}]}"
                      ) ;string->json
    0
  ) ;question-from-json
) ;define

(let ((j (question->json q1)))
  (check (json-ref j "id") => "scope")
  (check (json-ref j "label") => "Q1")
  (check (json-ref j "allowOther") => #t)
  (check (json-ref j "options" 0 "description") => "All files")
  (let ((j2
          (question->json (make-question "i" "p" "l" (vector (make-question-option "v" "L" #f)) #f)
          ) ;question->json
        ) ;j2
       ) ;
    (check (json-ref j2 "allowOther") => #f)
    (check (json-ref j2 "options" 0 "description") => '())
  ) ;let
) ;let

(check-report)

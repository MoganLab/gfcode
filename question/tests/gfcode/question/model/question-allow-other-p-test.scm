;; question-allow-other?
;; 查询题目是否允许自定义答案。
;;
;; 语法
;; ----
;; (question-allow-other? q)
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
;; boolean?
;; 允许自定义答案返回 #t，否则返回 #f。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define q1
  (question-from-json (string->json "{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"value\":\"full\",\"label\":\"Full\",\"description\":\"All files\"}]}"
                      ) ;string->json
    0
  ) ;question-from-json
) ;define

(check-true (question-allow-other? q1))
(check-false (question-allow-other? (question-from-json (string->json "{\"id\":\"x\",\"prompt\":\"?\",\"options\":[{\"value\":\"a\",\"label\":\"A\"}],\"allowOther\":false}"
                                                        ) ;string->json
                                      0
                                    ) ;question-from-json
             ) ;question-allow-other?
) ;check-false

(check-report)

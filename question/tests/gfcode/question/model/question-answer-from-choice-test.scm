;; question-answer-from-choice
;; 按用户选项索引或自定义文本构造答案记录。
;;
;; 语法
;; ----
;; (question-answer-from-choice q choice)
;;
;; 参数
;; ----
;; q
;; :
;; question?
;; 题目记录。
;; choice : integer? 或 string?
;; 0 起始的选项索引，或自定义文本。
;;
;; 返回值
;; ----
;; question-answer?
;; 选项答案带 index 且 was-custom? 为 #f；自定义答案修剪空白且 index 为 #f。

;; 不允许自定义、自定义文本为空白或空串时抛出
;; misc-error；选项索引越界抛出越界异常。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(define q1
  (question-from-json (string->json "{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"value\":\"full\",\"label\":\"Full\",\"description\":\"All files\"}]}"
                      ) ;string->json
    0
  ) ;question-from-json
) ;define

(let ((a1 (question-answer-from-choice q1 0))
      (a2 (question-answer-from-choice q1 "  hi  "))
     ) ;
  (check (question-answer-value a1) => "full")
  (check (question-answer-index a1) => 1)
  (check-false (question-answer-was-custom? a1))
  (check (question-answer-value a2) => "hi")
  (check-true (question-answer-was-custom? a2))
  (check (question-answer-index a2) => #f)
) ;let
(check-catch 'no-catch (question-answer-from-choice q1 " "))
(check-catch 'no-catch
  (question-answer-from-choice (make-question "x" "p" "l" #() #f) "custom")
) ;check-catch
(let ((raised #f))
  (catch #t
    (lambda () (question-answer-from-choice q1 5))
    (lambda args (set! raised #t))
  ) ;catch
  (check-true raised)
) ;let

(check-report)

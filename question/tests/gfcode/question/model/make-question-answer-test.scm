;; make-question-answer
;; 构造答案记录。
;;
;; 语法
;; ----
;; (make-question-answer id value label was-custom? index)
;;
;; 参数
;; ----
;; id,
;; value,
;; label
;; :
;; string?
;; 答案所属题 id、值与展示文本。
;; was-custom? : boolean?
;; 是否为自定义文本答案。
;; index : integer? 或 #f
;; 1 起始的选项序号；自定义答案为 #f。
;;
;; 返回值
;; ----
;; question-answer?
;; 新建的答案是记录。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(let ((a (make-question-answer "id" "v" "V" #f 2)))
  (check-true (question-answer? a))
  (check (question-answer-id a) => "id")
  (check (question-answer-value a) => "v")
  (check (question-answer-label a) => "V")
  (check-false (question-answer-was-custom? a))
  (check (question-answer-index a) => 2)
) ;let

(check-report)

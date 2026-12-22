;; make-question
;; 构造题目记录。
;;
;; 语法
;; ----
;; (make-question id prompt label options allow-other?)
;;
;; 参数
;; ----
;; id,
;; prompt,
;; label
;; :
;; string?
;; 题目标识、题干与标签。
;; options : vector?
;; 由 question-option? 组成的向量。
;; allow-other? : boolean?
;; 是否允许自定义文本答案。
;;
;; 返回值
;; ----
;; question?
;; 新建的题目记录。

(set! *load-path* (append (list "." ".." "../question") *load-path*))

(import (scheme base) (liii check) (liii json) (gfcode question model))

(check-set-mode! 'report-failed)

(let ((q (make-question "id" "P?" "L" #("opt") #f)))
  (check-true (question? q))
  (check (question-id q) => "id")
  (check (question-prompt q) => "P?")
  (check (question-label q) => "L")
  (check (question-options q) => #("opt"))
  (check-false (question-allow-other? q))
) ;let

(check-report)

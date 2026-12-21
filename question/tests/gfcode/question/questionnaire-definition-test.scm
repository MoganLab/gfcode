;; questionnaire-definition
;; 构造 question 工具定义：模型工具名、questions 数组 schema 与执行过程。
;;
;; 语法
;; ----
;; (questionnaire-definition)
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 具有 questions 数组 schema 和执行过程的工具定义；对模型暴露名 question，
;; 执行模式为 'sequential。

(set! *load-path* (append (list "." "..") *load-path*))

(import (liii check)
  (liii json)
  (liii pi ai tools definition)
  (gfcode question questionnaire)
) ;import

(check-set-mode! 'report-failed)

(let* ((def (questionnaire-definition))
       (schema (pi-tool-definition-parameters def))
       (questions (json-ref (json-ref schema "properties") "questions"))
      ) ;
  (check (pi-tool-definition-name def) => "question")
  (check (json-ref schema "required") => #("questions"))
  (check (json-ref (json-ref questions "items") "required")
    =>
    #("id" "prompt" "options")
  ) ;check
  (check-true (procedure? (pi-tool-definition-execute def)))
) ;let*

(check-report)

;; questionnaire-definition
;; 构造内置提问工具定义。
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
;; 具有 questions 数组 schema 和执行过程的工具定义。
(import (liii check)
  (liii json)
  (liii pi ai tools definition)
  (liii pi code core tools questionnaire)
) ;import
(check-set-mode! 'report-failed)
(let* ((def (questionnaire-definition))
       (schema (pi-tool-definition-parameters def))
       (questions (json-ref (json-ref schema "properties") "questions"))
      ) ;
  (check (pi-tool-definition-name def) => "questionnaire")
  (check (json-ref schema "required") => #("questions"))
  (check (json-ref (json-ref questions "items") "required")
    =>
    #("id" "prompt" "options")
  ) ;check
  (check-true (procedure? (pi-tool-definition-execute def)))
) ;let*

(check-report)

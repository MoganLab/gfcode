;; extension
;; question 扩展工厂：注册 question 工具。本文件验证加载与注册结果。
;;
;; 语法
;; ----
;; (extension api . opt-context)
;;
;; 参数
;; ----
;; api : extension-api?
;; 扩展宿主 API 实例。
;;
;; opt-context : extension-context（可选）
;; 扩展上下文。
;;
;; 返回值
;; ----
;; string?
;; 加载标记 "question-loaded"。

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii pi ai tools definition)
  (liii pi code core extensions)
  (gfcode question questionnaire)
) ;import

(check-set-mode! 'report-failed)

(define (get-question-path)
  (path->string
    (path-resolve (if (path-exists? (path "gfcode/question/index.scm"))
                    (path "gfcode/question/index.scm")
                    (path "../gfcode/question/index.scm")
                  ) ;if
    ) ;path-resolve
  ) ;path->string
) ;define

;; 1. 加载扩展并验证 question 工具注册
(let* ((api (make-extension-api))
       (res (pi-load-extension (get-question-path) api))
       (tool (find-extension-tool api "question"))
      ) ;
  (check (eq? (cdr (assq 'status res)) 'ok) => #t)
  (check (equal? (cdr (assq 'value res)) "question-loaded") => #t)
  (check (extension-tool-def? tool) => #t)
  (check (extension-tool-def-name tool) => "question")
  (check (procedure? (extension-tool-def-execute tool)) => #t)
  (check (extension-tool-def-default-active? tool) => #f)
  (check (extension-tool-def-execution-mode tool) => 'sequential)
  (check (extension-tool-def-snippet tool)
    =>
    "Ask the user one or more questions"
  ) ;check
  (check-true (procedure? (extension-tool-def-render-call tool)))
  (check-true (procedure? (extension-tool-def-render-result tool)))
) ;let*

;; 2. questionnaire-definition 直接构造的工具定义保持模型工具名与执行模式
(let* ((def (questionnaire-definition))
       (schema (extension-tool-def-parameters def))
       (questions (json-ref (json-ref schema "properties") "questions"))
      ) ;
  (check (extension-tool-def-name def) => "question")
  (check (json-ref schema "required") => #("questions"))
  (check (json-ref (json-ref questions "items") "required")
    =>
    #("id" "prompt" "options")
  ) ;check
  (check (extension-tool-def-execution-mode def) => 'sequential)
  (check (extension-tool-def-snippet def) => "Ask the user one or more questions")
) ;let*

(check-report)

;; execute-tool-call
;; 执行内置问卷并关联原工具调用。
;;
;; 语法
;; ----
;; (execute-tool-call name args :config cfg)
;;
;; 参数
;; ----
;; name：工具名；args：问题；cfg：可选问答端口。
;;
;; 返回值
;; ----
;; 内容和 JSON details；不可回答、无 UI 或取消时明确结算。
(import (scheme base)
  (liii check)
  (liii json)
  (liii pi code core tools)
  (liii pi agent tools)
  (liii pi ai message)
) ;import
(check-set-mode! 'report-failed)

(define qs
  (string->json "{\"questions\":[{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"label\":\"Local\",\"value\":\"local-only\"}],\"allowOther\":false},{\"id\":\"note\",\"label\":\"备注\",\"prompt\":\"Note?\",\"options\":[]}]}"
  ) ;string->json
) ;define

(define (ask args port)
  (pi-execute-one-tool-call (pi-tool-call-block "original" "questionnaire" args)
    #f
    1
    (list (cons 'execute-tool-call execute-tool-call)
      (cons 'questionnaire-port port)
    ) ;list
  ) ;pi-execute-one-tool-call
) ;define
(check-true (pi-tool-definition? (get-tool-definition "questionnaire")))
(check-true (pair? (member "questionnaire" PI_DEFAULT_TOOL_NAMES)))
(let* ((msg (ask qs (lambda (questions timeout) #(0 "  hello  "))))
       (d (pi-tool-result-message-details msg))
      ) ;
  (check (pi-tool-result-message-tool-call-id msg) => "original")
  (check (json-ref (vector-ref (json-ref d "questions") 0) "label") => "Q1")
  (check (json-ref (vector-ref (json-ref d "questions") 1) "label") => "备注")
  (check (json-ref d "answers")
    =>
    (string->json "[{\"id\":\"scope\",\"value\":\"local-only\",\"label\":\"Local\",\"wasCustom\":false,\"index\":1},{\"id\":\"note\",\"value\":\"hello\",\"label\":\"hello\",\"wasCustom\":true}]"
    ) ;string->json
  ) ;check
) ;let*
(for-each
  (lambda (port)
    (check (json-ref (pi-tool-result-message-details (ask qs port)) "cancelled")
      =>
      #t
    ) ;check
  ) ;lambda
  (list #f
    (lambda args #f)
    (lambda args (error "port failed"))
    (lambda args #("forbidden" "ok"))
    (lambda args #(0 " "))
  ) ;list
) ;for-each

(for-each
  (lambda (raw)
    (let ((msg (ask (string->json raw) (lambda args (error "unexpected UI")))))
      (check (pi-tool-result-message-is-error msg) => #t)
      (check (json-ref (pi-tool-result-message-details msg) "questions") => #())
    ) ;let
  ) ;lambda
  '("{\"questions\":[]}"
    "{\"questions\":[{\"id\":\"x\",\"prompt\":\"?\",\"options\":[]},{\"id\":\"x\",\"prompt\":\"?\",\"options\":[]}]}"
    "{\"questions\":[{\"id\":\"x\",\"prompt\":\"?\",\"options\":[],\"allowOther\":false}]}")
) ;for-each

(check-report)

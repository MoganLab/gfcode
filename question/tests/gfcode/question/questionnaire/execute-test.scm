;; execute
;; 执行 question 工具并关联原工具调用：经核心 execute-tool-call 分发到
;; question 扩展的工具执行过程，覆盖选择、自定义、取消、无 UI 与非法输入。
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

(set! *load-path* (append (list "." "..") *load-path*))

(import (scheme base)
  (liii check)
  (liii json)
  (liii path)
  (liii pi agent tools)
  (liii pi ai message)
  (liii pi ai tools definition)
  (liii pi code core tools)
  (liii pi code core extensions)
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

(define api (make-extension-api))
(pi-load-extension (get-question-path) api)

(define qs
  (string->json "{\"questions\":[{\"id\":\"scope\",\"prompt\":\"Scope?\",\"options\":[{\"label\":\"Local\",\"value\":\"local-only\"}],\"allowOther\":false},{\"id\":\"note\",\"label\":\"备注\",\"prompt\":\"Note?\",\"options\":[]}]}"
  ) ;string->json
) ;define

(define (ask args port)
  (with-extension-registry api
    (lambda ()
      (pi-execute-one-tool-call (pi-tool-call-block "original" "question" args)
        #f
        1
        (list (cons 'execute-tool-call execute-tool-call)
          (cons 'custom-ui
            (and port (lambda (factory-name qargs) (port (list->vector (car qargs)))))
          ) ;cons
        ) ;list
      ) ;pi-execute-one-tool-call
    ) ;lambda
  ) ;with-extension-registry
) ;define

(with-extension-registry api
  (lambda () (check-true (pi-tool-definition? (get-tool-definition "question"))))
) ;with-extension-registry

(let* ((msg (ask qs (lambda (questions) #(0 "  hello  "))))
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

;; custom UI 参数与 details 均为纯可序列化 alist/vector，且字段表示与重构前一致
(let ((seen #f))
  (define args
    (string->json "{\"questions\":[{\"id\":\"a\",\"prompt\":\"A?\",\"options\":[{\"value\":\"v\",\"label\":\"V\",\"description\":\"d\"}],\"allowOther\":false}]}"
    ) ;string->json
  ) ;define
  (ask args (lambda (questions) (set! seen questions) #(0)))
  (check-true (vector? seen))
  (let ((q0 (vector-ref seen 0)))
    (check-true (list? q0))
    (check-true (string? (car (car q0))))
    (check (json-ref q0 "label") => "Q1")
    (check (json-ref q0 "allowOther") => #f)
    (check (json-ref q0 "options" 0 "description") => "d")
  ) ;let
) ;let

;; 部分作答失败时，details.questions 保留全部规范化题目，cancelled 为 true
(let* ((args (string->json "{\"questions\":[{\"id\":\"a\",\"prompt\":\"A?\",\"options\":[{\"value\":\"v\",\"label\":\"V\"}]},{\"id\":\"b\",\"prompt\":\"B?\",\"options\":[{\"value\":\"w\",\"label\":\"W\"}]}]}"
             ) ;string->json
       ) ;args
       (d
         (pi-tool-result-message-details (ask args (lambda (questions) #(0 -1))))
       ) ;d
      ) ;
  (check (json-ref d "cancelled") => #t)
  (check (= (vector-length (json-ref d "questions")) 2) => #t)
  (check (json-ref d "answers") => #())

) ;let*

(check-report)

;; questionnaire
;; 在真实宿主队列中验证问卷与 Execute 续轮。
;;
;; 语法
;; ----
;; (run-session-flow parsed deps prompt initial emit file)
;;
;; 参数
;; ----
;; deps 注入本地模型与选择回调，file 指向临时会话。
;;
;; 返回值
;; ----
;; 从会话检查匹配的问答、执行提示及完成卡。

(set! *load-path*
  (append '("../code" "../agent" "../ai" "../gfsh" "../bash" "../question")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii path)
  (liii uuid)
  (liii json)
  (liii check)
  (liii list)
  (liii string)
  (liii pi code modes flow)
  (liii pi code core tools)
  (liii pi code core extensions)
  (liii pi code core compaction session)
  (liii pi ai message)
) ;import
(check-set-mode! 'report-failed)
(let ((reg (make-extension-registry))
      (file (path->string (path-join (path-temp-dir) (uuid4))))
      (original '("write" "question" "read" "extra"))
      (calls 0)
      (menus 0)
     ) ;
  (define (ask id)
    (pi-assistant-message (list (pi-tool-call-block id
                                  "question"
                                  (string->json "{\"questions\":[{\"id\":\"x\",\"prompt\":\"Pick\",\"options\":[{\"value\":\"yes\",\"label\":\"Yes\"}]}]}"
                                  ) ;string->json
                                ) ;pi-tool-call-block
                          ) ;list
      :stop-reason "toolUse"
    ) ;pi-assistant-message
  ) ;define
  (define (answer msgs id)
    (let ((r (car (reverse msgs))))
      (check (pi-tool-result-message-tool-call-id r) => id)
      (json-ref (pi-tool-result-message-details r) "answers" 0 "value")
    ) ;let
  ) ;define
  (define (request p c msgs sp tools emit timeout)
    (set! calls (+ calls 1))
    (case calls
     ((1)
      (check tools => '("write" "question" "read"))
      (check (string-contains? sp "Use question") => #t)
      (ask "initial")
     ) ;
     ((2)
      (check (answer msgs "initial") => "yes")
      (pi-assistant-message (list (pi-thinking-block "Plan:\n1. Wrong draft")
                              (pi-text-block "Plan:\n1. Inspect file")
                            ) ;list
        :stop-reason "stop"
      ) ;pi-assistant-message
     ) ;
     ((3) (ask "refine"))
     ((4)
      (check tools => '("write" "question" "read"))
      (check (string-contains? sp "use it to refine the plan") => #t)
      (pi-assistant-message
        (list (pi-text-block (string-append "Plan:\n1. Inspect file: " (answer msgs "refine"))
              ) ;pi-text-block
        ) ;list
        :stop-reason "stop"
      ) ;pi-assistant-message
     ) ;
     ((5) (ask "execute"))
     (else (check (answer msgs "execute") => "yes")
       (check tools => original)
       (check (string-contains? sp "resume the current unfinished step") => #t)
       (check (string-contains? sp "Inspect file: yes") => #t)
       (pi-assistant-message (list (pi-text-block "[DONE:1]")) :stop-reason "stop")
     ) ;else
    ) ;case
  ) ;define
  (dynamic-wind (lambda () #t)
    (lambda ()
      (check (cdr (assq 'status (pi-load-extension "gfcode/plan-mode/index.scm" reg)))
        =>
        'ok
      ) ;check
      (check
        (cdr
          (assq 'status
            (pi-load-extension (if (file-exists? "question/gfcode/question/index.scm")
                                 "question/gfcode/question/index.scm"
                                 "../question/gfcode/question/index.scm"
                               ) ;if
              reg
            ) ;pi-load-extension
          ) ;assq
        ) ;cdr
        =>
        'ok
      ) ;check
      (for-each
        (lambda (augment) (augment '() '((plan . #t))))
        (extension-registry-augmenters-list reg)
      ) ;for-each
      (run-session-flow '((no-skills . #t) (no-auto-compact . #t))
        (list (cons 'registry reg)
          (cons 'config-dir (path-temp-dir))
          (cons 'tools original)
          (cons 'request-fn request)
          (cons 'execute-tool-call execute-tool-call)
          (cons 'custom-ui (lambda (factory-name qargs) #(0)))
          (cons 'extension-ui
            (list (cons 'preview (lambda args #t))
              (cons 'custom
                (lambda (factory-name cargs)
                  (check factory-name => "questionnaire")
                  (check (pair? cargs) => #t)
                  (set! menus (+ menus 1))
                  (if (= menus 1) #("confirm the file") #(0))
                ) ;lambda
              ) ;cons
            ) ;list
          ) ;cons
        ) ;list
        "plan"
        #f
        (lambda (msgs) #t)
        file
      ) ;run-session-flow
      (check calls => 6)
      (check menus => 2)
      (let ((entries (pi-read-session-entries file)))
        (check
          (map (lambda (e) (json-ref e "customType"))
            (filter (lambda (e) (equal? "custom_message" (json-ref e "type"))) entries)
          ) ;map
          =>
          '("plan-todo-list" "plan-todo-list" "plan-mode-execute"
            "plan-complete")
        ) ;check
      ) ;let
    ) ;lambda
    (lambda () (when (file-exists? file) (delete-file file)))
  ) ;dynamic-wind
) ;let

(check-report)

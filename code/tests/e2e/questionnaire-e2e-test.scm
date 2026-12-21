;; questionnaire-e2e
;; 假模型的原工具调用经 worker channel 到达虚拟 TUI，回复继续同一 agent loop。
;;
;; 语法
;; ----
;; (run-agent-loop cfg messages prompt ...)
;;
;; 参数
;; ----
;; cfg：显式启用 question 扩展工具，经注册表绑定后分发；request：本地两步假模型。
;;
;; 返回值
;; ----
;; 第二次请求含原 toolCallId 和用户选择；主编辑器焦点恢复。
(set! *load-path*
  (append '("../app" "../highlight" "../view" "../question" "app" "highlight"
            "view" "question")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii go)
  (liii check)
  (liii json)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive questionnaire)
  (liii pi agent loop)
  (liii pi ai message)
  (liii pi code core tools)
  (liii pi code core extensions)
) ;import
(check-set-mode! 'report-failed)

(define (run-fake events finished)
  (let* ((question-path (if (file-exists? "question/gfcode/question/index.scm")
                          "question/gfcode/question/index.scm"
                          "../question/gfcode/question/index.scm"
                        ) ;if
         ) ;question-path
         (api (make-extension-api))
        ) ;
    (pi-load-extension question-path api)
    (with-extension-registry api
      (lambda ()
        (let ((calls 0)
              (observed #f)
              (cfg (list '(tools "question")
                     (cons 'execute-tool-call execute-tool-call)
                     (cons 'questionnaire-port (make-questionnaire-port events))
                   ) ;list
              ) ;cfg
             ) ;
          (define (request p c msgs sp tools emit timeout)
            (set! calls (+ calls 1))
            (if (= calls 1)
              (pi-assistant-message (list (pi-tool-call-block "ask-1"
                                            "question"
                                            (string->json "{\"questions\":[{\"id\":\"x\",\"prompt\":\"Pick\",\"options\":[{\"value\":\"v\",\"label\":\"Choice\"}]}]}"
                                            ) ;string->json
                                          ) ;pi-tool-call-block
                                    ) ;list
                :stop-reason "toolUse"
              ) ;pi-assistant-message
              (let* ((r (car (reverse msgs))) (details (pi-tool-result-message-details r)))
                (set! observed
                  (list (pi-tool-result-message-tool-call-id r)
                    (json-ref (vector-ref (json-ref details "answers") 0) "value")
                  ) ;list
                ) ;set!
                (pi-assistant-message (list (pi-text-block "done")) :stop-reason "stop")
              ) ;let*
            ) ;if
          ) ;define
          (run-agent-loop cfg (list (pi-user-message "ask")) "" #f 10 2 0 #f request)
          (chan-send! finished (cons calls observed))
        ) ;let
      ) ;lambda
    ) ;with-extension-registry
  ) ;let*
) ;define
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (events (make-chan 3))
       (finished (make-chan 1))
      ) ;
  (go-call run-fake events finished)
  (let ((request (chan-recv! events 15000 #f)))
    (check (and request (car request)) => 'questionnaire)
    (when request
      (apply handle-questionnaire! app (cdr request))
      (pi-app-handle-input! app 'enter)
    ) ;when
    (check (chan-recv! finished 15000 #f) => '(2 "ask-1" "v"))
    (check (pi-app-active-selector app) => #f)
  ) ;let
) ;let*

(check-report)

;; questionnaire-cancel-e2e
;; 假模型的 question 工具调用经通用 custom UI 请求到达前台，
;; 用户按 Esc 取消后回传 #f，工具结果 cancelled=true 且 agent 继续完成。
;;
;; 语法
;; ----
;; (run-agent-loop cfg messages prompt ...)
;;
;; 参数
;; ----
;; cfg：启用 question 扩展工具并配置 custom-ui 调度；request：本地两步假模型。
;;
;; 返回值
;; ----
;; 第二次请求含原 toolCallId 且 details.cancelled 为 #t；主选择器关闭。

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
  (liii pi code core extensions render)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode question interactive)
  (liii pi agent loop)
  (liii pi ai message)
  (liii pi code core tools)
  (liii pi code core extensions)
) ;import
(check-set-mode! 'report-failed)

(register-extension-component-factory!
  (make-extension-component-factory "questionnaire"
    :source "question"
    :make
    (lambda (args done)
      (make-questionnaire-component (if (pair? args) (list->vector (car args)) #())
        done
      ) ;make-questionnaire-component
    ) ;lambda
  ) ;make-extension-component-factory
) ;register-extension-component-factory!

(define (run-fake events answers finished)
  (let ((api (make-extension-api)))
    (pi-load-extension (if (file-exists? "question/gfcode/question/index.scm")
                         "question/gfcode/question/index.scm"
                         "../question/gfcode/question/index.scm"
                       ) ;if
      api
    ) ;pi-load-extension
    (with-extension-registry api
      (lambda ()
        (let* ((ui (make-extension-ui events answers))
               (custom-dispatch (cdr (assq 'custom ui)))
               (calls 0)
               (observed #f)
               (cfg (list '(tools "question")
                      (cons 'execute-tool-call execute-tool-call)
                      (cons 'custom-ui custom-dispatch)
                    ) ;list
               ) ;cfg
              ) ;
          (define (request p c msgs sp tools emit timeout)
            (set! calls (+ calls 1))
            (if (= calls 1)
              (pi-assistant-message (list (pi-tool-call-block "ask-cancel"
                                            "question"
                                            (string->json "{\"questions\":[{\"id\":\"x\",\"prompt\":\"Pick\",\"options\":[{\"value\":\"v\",\"label\":\"Choice\"}]}]}"
                                            ) ;string->json
                                          ) ;pi-tool-call-block
                                    ) ;list
                :stop-reason "toolUse"
              ) ;pi-assistant-message
              (let* ((r (car (reverse msgs))) (details (pi-tool-result-message-details r)))
                (set! observed
                  (list (pi-tool-result-message-tool-call-id r) (json-ref details "cancelled"))
                ) ;set!
                (pi-assistant-message (list (pi-text-block "done")) :stop-reason "stop")
              ) ;let*
            ) ;if
          ) ;define
          (run-agent-loop cfg (list (pi-user-message "ask")) "" #f 10 2 0 #f request)
          (chan-send! finished (cons calls observed))
        ) ;let*
      ) ;lambda
    ) ;with-extension-registry
  ) ;let
) ;define

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (events (make-chan 3))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (finished (make-chan 1))
      ) ;
  (go-call run-fake events answers finished)
  (let ((ev (chan-recv! events 15000 #f)))
    (check (and (pair? ev) (car ev)) => 'extension_custom)
    (when (and (pair? ev) (eq? (car ev) 'extension_custom))
      (apply handle-extension-custom! app (cdr ev))
      (pi-app-handle-input! app 'escape)
    ) ;when
    (check (chan-recv! finished 15000 #f) => '(2 "ask-cancel" #t))
    (check (pi-app-active-selector app) => #f)
  ) ;let
) ;let*

(check-report)

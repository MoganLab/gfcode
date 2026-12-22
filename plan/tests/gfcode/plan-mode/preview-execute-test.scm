;; preview-execute
;; 真实预览与问卷通道下，连续两次 Enter 从 plan.md 预览进入 Execute 并启动执行。
;;
;; 语法
;; ----
;; 本文件直接运行回归场景，不导出函数。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; 预览 Enter 后打开 Plan mode - what next? 决策组件；再次 Enter 选择 Execute，
;; 恢复规划前工具，发送 plan-todo-list 与 plan-mode-execute。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../question" "../guard")
    *load-path*
  ) ;append
) ;set!

(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii string)
  (liii time)
  (liii tui)
  (liii tui component)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

(define (run-plan-session events answers finished)
  (let* ((ui-table (make-extension-ui events answers))
         (active '("read" "bash"))
         (sends '())
         (extra
           (list (cons 'branch-entries (lambda () '()))
             (cons 'get-active-tools (lambda () active))
             (cons 'set-active-tools! (lambda (names) (set! active names)))
             (cons 'append-state! (lambda args #t))
             (cons 'send-message!
               (lambda (type . rest) (set! sends (append sends (list type))))
             ) ;cons
             (cons 'send-user-message! (lambda args #t))
             (cons 'ui
               (lambda (key . args)
                 (let ((entry (assq key ui-table)))
                   (and entry (apply (cdr entry) args))
                 ) ;let
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;extra
         (handler (make-plan-session (make-extension-context :extra extra) #t))
        ) ;
    (handler 'agent_end
      (list
        (cons 'messages
          (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect file"))
                  :stop-reason "stop"
                ) ;pi-assistant-message
          ) ;list
        ) ;cons
      ) ;list
    ) ;handler
    (chan-send! finished (list active sends))
  ) ;let*
) ;define

(define (selector-has? app text)
  (let ((sel (pi-app-active-selector app)))
    (and sel
      (any (lambda (line) (string-contains? line text)) (component-render sel 90))
    ) ;and
  ) ;let
) ;define

(define (wait-for app pred)
  (let loop
    ((n 0))
    (pi-app-poll-events! app)
    (cond ((pred) #t)
          ((> n 250) #f)
          (else (sleep 0.02) (loop (+ n 1)))
    ) ;cond
  ) ;let
) ;define

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32)))
       (events (pi-app-event-chan app))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (finished (make-chan 1))
      ) ;
  (go-call run-plan-session events answers finished)
  (check (wait-for app (lambda () (selector-has? app "Enter continue"))) => #t)
  (pi-app-handle-input! app 'enter)
  (check (wait-for app (lambda () (selector-has? app "Plan mode - what next?")))
    =>
    #t
  ) ;check
  (pi-app-handle-input! app 'enter)
  (let ((result (chan-recv! finished 10000 #f)))
    (check (and (pair? result) (car result)) => '("read" "bash"))
    (check (and (pair? result) (cadr result))
      =>
      '("plan-todo-list" "plan-mode-execute")
    ) ;check
  ) ;let
  (check (pi-app-active-selector app) => #f)
) ;let*

(check-report)

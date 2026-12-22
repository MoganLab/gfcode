;; Plan 公共 Todo 展示与快照生命周期
;; 验证执行态 Widget 使用 aboveEditor 紧凑样式、同步完整清单快照，
;; 进度只映射明确的完成项，并在完成、退出和重新规划时清理展示与快照。
;;
;; 语法
;; ----
;; 直接运行测试脚本。
;;
;; 参数
;; ----
;; 无。
;;
;; 返回值
;; ----
;; check-report 汇总测试结果。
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
  (liii tui)
  (only (liii tui terminal) virtual-terminal-resize!)
  (liii tui text-width)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode view theme)
  (gfcode plan-mode lifecycle)
  (gfcode plan-mode state)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-todos)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive render)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

(define* (assistant text (reason "stop"))
  (pi-assistant-message (list (pi-text-block text)) :stop-reason reason)
) ;define*

(define* (end handler text (reason "stop"))
  (handler 'agent_end (list (cons 'messages (list (assistant text reason)))))
) ;define*

(define* (make-harness (entries '()))
  (let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
         (decision (vector #f))
         (sends (vector '()))
         (notices (vector '()))
         (snapshots (vector '()))
         (extra
           (list (cons 'branch-entries (lambda () entries))
             (cons 'get-active-tools (lambda () '("read" "bash")))
             (cons 'set-active-tools! (lambda args #t))
             (cons 'append-state!
               (lambda (key data)
                 (vector-set! snapshots 0 (cons data (vector-ref snapshots 0)))
               ) ;lambda
             ) ;cons
             (cons 'send-message!
               (lambda (type text . rest)
                 (vector-set! sends 0 (append (vector-ref sends 0) (list (list type text))))
               ) ;lambda
             ) ;cons
             (cons 'send-user-message! (lambda args #t))
             (cons 'ui
               (lambda (key . args)
                 (case key
                  ((preview) #t)
                  ((custom) (and (vector-ref decision 0) (vector (vector-ref decision 0))))
                  ((notify) (vector-set! notices 0 (cons (car args) (vector-ref notices 0))) #t)
                  ((widget status) (apply handle-extension-ui! app key args) #t)
                  (else #f)
                 ) ;case
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;extra
         (handler (make-plan-session (make-extension-context :extra extra) #t))
         (ui-state (%pi-app-extension-ui app))
        ) ;
    (lambda (op . args)
      (case op
       ((handler) handler)
       ((app) app)
       ((ui-state) ui-state)
       ((execute)
        (vector-set! decision 0 0)
        (handler 'toggle "")
        (vector-set! decision 0 #f)
       ) ;
       ((widget) (extension-ui-state-ref ui-state 'widget (car args)))
       ((snapshot) (%pi-app-todos-snapshot app))
       ((sends) (vector-ref sends 0))
       ((notices) (vector-ref notices 0))
       ((latest-snapshot)
        (and (pair? (vector-ref snapshots 0)) (car (vector-ref snapshots 0)))
       ) ;
      ) ;case
    ) ;lambda
  ) ;let*
) ;define*

(define (start-plan! h steps)
  (let ((text
          (string-append "Plan:\n"
            (string-join
              (map (lambda (s n) (string-append (number->string n) ". " s))
                steps
                (iota (length steps) 1)
              ) ;map
              "\n"
            ) ;string-join
          ) ;string-append
        ) ;text
       ) ;
    (end (h 'handler) text)
  ) ;let
) ;define

(define many-steps
  (map (lambda (n)
         (string-append "步骤" (number->string n) " 保留完整中文描述")
       ) ;lambda
    (iota 8 1)
  ) ;map
) ;define

(define h (make-harness))

(check ((h 'handler) 'todos '()) => #t)
(check (h 'notices) => '("No todos."))

(start-plan! h many-steps)
(check (h 'widget "plan-mode") => #f)
(check (h 'snapshot) => #f)

((h 'handler) 'todos '())
(check (string-contains? (car (h 'notices)) "1. ☐ 步骤1 保留完整中文描述")
  =>
  #t
) ;check
(check (h 'snapshot) => #f)

(h 'execute)
(check (h 'widget "plan-mode-preview") => #f)
(check (car (%pi-app-plan-snapshot (h 'app))) => "Plan:")

(let ((widget (h 'widget "plan-mode")))
  (check (extension-widget-placement (extension-ui-state-widget-ref (h 'ui-state) "plan-mode")
         ) ;extension-widget-placement
    =>
    'above
  ) ;check
  (check (length widget) => 6)
  (check (string-contains? (strip-ansi (car widget)) "☐ #1") => #t)
  (check-false (any (lambda (line) (string-contains? line "▶")) widget))
) ;let

(let ((snap (h 'snapshot)))
  (check (length snap) => 8)
  (check
    (map (lambda (e) (cdr (assq 'id e))) snap)
    =>
    (iota 8 1)
  ) ;check
  (check
    (map (lambda (e) (cdr (assq 'status e))) snap)
    =>
    '(pending pending pending pending pending pending pending pending)
  ) ;check
  (check (cdr (assq 'title (car snap))) => (car many-steps))
) ;let

((h 'handler) 'agent_start '())
((h 'handler) 'turn_end (list (cons 'message (assistant "[DONE:1]"))))
(let ((snap (h 'snapshot)))
  (check
    (map (lambda (e) (cdr (assq 'status e))) snap)
    =>
    '(done pending pending pending pending pending pending pending)
  ) ;check
) ;let
(check (string-contains? (car (h 'widget "plan-mode")) %fg-added) => #t)

(pi-app-submit! (h 'app) "/todos")
(check (pi-app-todos-active? (h 'app)) => #t)
(check (chan-try-recv! (pi-app-jobs-chan (h 'app)) #f) => #f)
(let ((preview-text
        (string-join
          (map strip-ansi (component-render (pi-app-active-selector (h 'app)) 80))
          "\n"
        ) ;string-join
      ) ;preview-text
     ) ;
  (check (string-contains? preview-text "步骤8 保留完整中文描述") => #t)
) ;let
(pi-app-handle-input! (h 'app) 'escape)
(check (pi-app-todos-active? (h 'app)) => #f)

(let ((widget-lines (map strip-ansi (h 'widget "plan-mode"))))
  (check
    (every (lambda (line) (<= (display-width line) 120)) widget-lines)
    =>
    #t
  ) ;check
  (check (any (lambda (line) (string-contains? line "#1")) widget-lines) => #t)
) ;let
(let ((term (pi-app-term (h 'app))))
  (virtual-terminal-resize! term 40 24)
  (%pi-app-handle-resize! (h 'app))
  (let-values (((raw-frame _) (pi-app-frame-lines (h 'app))))
    (check
      (any (lambda (line) (string-contains? (strip-ansi line) "#1")) raw-frame)
      =>
      #t
    ) ;check
  ) ;let-values
  (virtual-terminal-resize! term 80 24)
  (%pi-app-handle-resize! (h 'app))
) ;let

(let* ((snap (h 'latest-snapshot))
       (entries (list (list (cons "type" "custom") (cons "customType" "plan-mode") (cons "data" snap))
                ) ;list
       ) ;entries
       (restored (make-harness entries))
      ) ;
  (check (length (restored 'snapshot)) => 8)
  (check
    (cdr (assq 'status (car (restored 'snapshot))))
    =>
    'done
  ) ;check
  (check (extension-widget-placement (extension-ui-state-widget-ref (restored 'ui-state) "plan-mode")
         ) ;extension-widget-placement
    =>
    'above
  ) ;check
) ;let*

((h 'handler) 'toggle plan-replan-arg)
(check (h 'widget "plan-mode") => #f)
(check (h 'snapshot) => #f)
(check (assoc "plan-todo-list" (reverse (h 'sends)))
  =>
  '("plan-todo-list"
    "1. ✓ 步骤1 保留完整中文描述\n2. ☐ 步骤2 保留完整中文描述\n3. ☐ 步骤3 保留完整中文描述\n4. ☐ 步骤4 保留完整中文描述\n5. ☐ 步骤5 保留完整中文描述\n6. ☐ 步骤6 保留完整中文描述\n7. ☐ 步骤7 保留完整中文描述\n8. ☐ 步骤8 保留完整中文描述")
) ;check
(check
  (string-contains? (car (last (h 'sends))) "plan-mode-replan")
  =>
  #t
) ;check

(define exiting (make-harness))
(start-plan! exiting '("One" "Two"))
(exiting 'execute)
(check (pair? (exiting 'snapshot)) => #t)
((exiting 'handler) 'toggle "--quit")
(check (exiting 'widget "plan-mode") => #f)
(check (exiting 'snapshot) => #f)
(check (exiting 'widget "plan-mode-preview") => #f)
((exiting 'handler) 'todos '())
(check (exiting 'notices) => '("No todos."))

(define completing (make-harness))
(start-plan! completing '("Only step"))
(completing 'execute)
(pi-app-submit! (completing 'app) "/todos")
(check (pi-app-todos-active? (completing 'app)) => #t)
((completing 'handler) 'agent_start '())
(end (completing 'handler) "[DONE:1]")
(check (pi-app-todos-active? (completing 'app)) => #f)
(check (completing 'widget "plan-mode") => #f)
(check (completing 'snapshot) => #f)
(check (assoc "plan-complete" (completing 'sends))
  =>
  '("plan-complete" "Plan complete!\n1. ✓ Only step")
) ;check

(check-report)

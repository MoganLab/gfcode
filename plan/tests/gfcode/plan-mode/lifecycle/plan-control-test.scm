;; plan-control
;; 生成期间经控制通道切换 plan/autoplan 模式与 --quit 退出：lifecycle 在
;; before_agent_start（每轮请求前）与 accept-planning-result!（生成结束）前
;; 排空控制通道，使生成期间提交的切换与退出在下一个检查点生效。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag (auto #f))
;;
;; 参数
;; ----
;; ctx : extension-context
;; flag : boolean 是否以规划态启动。
;; control : chan? 规划专用控制通道，extra 中以 'plan-control-chan 提供。
;;
;; 返回值
;; ----
;; before_agent_start 前排空控制指令切到目标模式；agent_end 前排空，
;; --quit 则丢弃本次生成的计划直接退出；switch 则按最新模式处理结果。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii go)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

;; 生成期间经控制通道切换模式与退出：plan 态生成中前台写入 (switch . #t)，
;; before_agent_start 排空后切到 autoplan；--quit 使 agent_end 丢弃计划退出。
(let* ((active '("edit" "read" "question"))
       (statuses '())
       (sends '())
       (previews 0)
       (questionnaires 0)
       (control (make-chan 16))
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda (type . rest) (set! sends (append sends (list type))))
           ) ;cons
           (cons 'send-user-message! (lambda args #t))
           (cons 'plan-control-chan control)
           (cons 'ui
             (lambda (key . args)
               (case key
                ((status)
                 (set! statuses (append statuses (list (cons (car args) (cadr args)))))
                ) ;
                ((preview) (set! previews (+ previews 1)) #t)
                ((custom)
                 (and (equal? (car args) "questionnaire")
                   (set! questionnaires (+ questionnaires 1))
                   #(1)
                 ) ;and
                ) ;
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  (define (status)
    (cdr (assoc "plan-mode" (reverse statuses)))
  ) ;define
  ;; 生成期间（before_agent_start 前）写入 (switch . #t) 切到 autoplan
  (chan-try-send! control (cons 'switch #t))
  (handler 'before_agent_start '((system-prompt . "base")))
  (check (status)
    =>
    "📝 autoplan · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
  ) ;check
  (check (member "question" active) => #f)
  ;; 生成结束：autoplan 有效计划直接执行（不预览不问卷）
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Do")) :stop-reason "stop")
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 0)
  (check questionnaires => 0)
  (check sends => '("plan-todo-list" "plan-mode-execute"))
) ;let*

;; 生成期间 --quit 使 agent_end 丢弃计划并退出，不预览不执行
(let* ((active '("edit" "read" "question"))
       (sends '())
       (previews 0)
       (questionnaires 0)
       (control (make-chan 16))
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda (type . rest) (set! sends (append sends (list type))))
           ) ;cons
           (cons 'send-user-message! (lambda args #t))
           (cons 'plan-control-chan control)
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((custom)
                 (and (equal? (car args) "questionnaire")
                   (set! questionnaires (+ questionnaires 1))
                   #(0)
                 ) ;and
                ) ;
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  ;; 生成中 --quit
  (chan-try-send! control '(quit))
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Do")) :stop-reason "stop")
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 0)
  (check questionnaires => 0)
  (check sends => '())
  ;; 退出后恢复全部工具
  (check-true (equal? active '("edit" "read" "question")))
) ;let*

;; 连续切换以最后一次为准：switch #t 后 switch #f，最终按 plan 处理结果
(let* ((active '("edit" "read" "question"))
       (previews 0)
       (questionnaires 0)
       (control (make-chan 16))
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
           (cons 'plan-control-chan control)
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((custom)
                 (and (equal? (car args) "questionnaire")
                   (set! questionnaires (+ questionnaires 1))
                   #(2)
                 ) ;and
                ) ;
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  ;; 连续写入两条 switch，最后一次为准
  (chan-try-send! control (cons 'switch #t))
  (chan-try-send! control (cons 'switch #f))
  (handler 'before_agent_start '((system-prompt . "base")))
  ;; 最终为 plan：恢复 question
  (check (member "question" active) => '("question"))
  ;; plan 生成有效计划后走预览决策（选 Stay）
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Do")) :stop-reason "stop")
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 1)
  (check questionnaires => 1)
) ;let*

;; 单通道 switch-task 原子完成模式切换与 follow-up 任务入队，
;; 不需要前台向 follow-up 通道补偿或撤回
(let* ((active '("edit" "read" "question"))
       (statuses '())
       (sent '())
       (control (make-chan 16))
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda (type . rest) (set! sent (append sent (list type))))
           ) ;cons
           (cons 'send-user-message!
             (lambda (text mode trigger?)
               (set! sent (append sent (list (list text mode trigger?))))
               #t
             ) ;lambda
           ) ;cons
           (cons 'plan-control-chan control)
           (cons 'ui
             (lambda (key . args)
               (case key
                ((status)
                 (set! statuses (append statuses (list (cons (car args) (cadr args)))))
                ) ;
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  (chan-try-send! control '(switch-task #t "do the task"))
  (handler 'before_agent_start '((system-prompt . "base")))
  (check (cdr (assoc "plan-mode" (reverse statuses)))
    =>
    "📝 autoplan · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
  ) ;check
  (check sent => '(("do the task" follow-up #t)))
  ;; 生成结束前排空任务指令同样只触发一次入队
  (chan-try-send! control '(switch-task #f "second task"))
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Do")) :stop-reason "stop")
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check sent => '(("do the task" follow-up #t) ("second task" follow-up #t)))
) ;let*

(check-report)

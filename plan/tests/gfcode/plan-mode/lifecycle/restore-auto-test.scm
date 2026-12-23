;; restore-auto
;; 显式 --plan --auto 恢复处于规划态的会话快照（含尚无计划的快照）时保持
;; 自动规划模式：排除 question 工具、状态栏与提示词为 autoplan；恢复本身
;; 不执行旧计划，后续新生成的有效计划跳过预览与问卷直接执行。

;; 语法
;; ----
;; (make-plan-session ctx #t #t)

;; 参数
;; ----
;; ctx : extension-context，branch-entries 返回规划态快照。

;; 返回值
;; ----
;; procedure，恢复自动规划的事件处理过程。

(import (scheme base)
  (liii check)
  (liii string)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define empty-planning-entries
  (list
    (list '("type" . "custom")
      '("customType" . "plan-mode")
      (list (cons "data"
              (list (cons "enabled" 'true)
                (cons "executing" 'false)
                (cons "toolsBeforePlanMode" #("edit" "read" "question"))
                (cons "todos" #())
              ) ;list
            ) ;cons
      ) ;list
    ) ;list
  ) ;list
) ;define

(let ((active '("edit" "read" "question"))
      (statuses '())
      (sends '())
      (previews 0)
      (questions 0)
     ) ;
  (define extra
    (list (cons 'branch-entries (lambda () empty-planning-entries))
      (cons 'get-active-tools (lambda () active))
      (cons 'set-active-tools! (lambda (names) (set! active names)))
      (cons 'append-state! (lambda args #t))
      (cons 'send-message!
        (lambda (type . rest) (set! sends (append sends (list type))))
      ) ;cons
      (cons 'send-user-message! (lambda args #t))
      (cons 'ui
        (lambda (key . args)
          (case key
           ((status)
            (when (equal? (car args) "plan-mode")
              (set! statuses (cons (cadr args) statuses))
            ) ;when
           ) ;
           ((preview) (set! previews (+ previews 1)) #t)
           ((custom) (set! questions (+ questions 1)) #(0))
           (else #f)
          ) ;case
        ) ;lambda
      ) ;cons
    ) ;list
  ) ;define
  (define handler (make-plan-session (make-extension-context :extra extra) #t #t))
  (check (member "question" active) => #f)
  (check (car statuses)
    =>
    "📝 plan --auto · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
  ) ;check
  (let ((sp
          (cdr
            (assq 'system-prompt (handler 'before_agent_start '((system-prompt
                                                                  . "BASE"))))
          ) ;cdr
        ) ;sp
       ) ;
    (check (string-contains? sp "Auto mode:") => #t)
  ) ;let
  (check previews => 0)
  (check sends => '())
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Run new task"))
                :stop-reason "stop"
              ) ;pi-assistant-message
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 0)
  (check questions => 0)
  (check (member "plan-mode-execute" sends) => '("plan-mode-execute"))
) ;let

(check-report)

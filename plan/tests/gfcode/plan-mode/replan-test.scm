;; replan
;; 执行态下以哨兵参数调用 toggle 触发暂停重新规划：恢复只读工具、
;; 推送 guard 叠加层、发送梳理工作区并主动询问的提示，不再续轮执行。
;; 前台非阻塞回看与决策菜单不经过 worker；用户选择"暂停"后由前台
;; 中止当前任务，待 agent_settled 后以哨兵参数提交 /plan 触发本分支。
;;
;; 语法
;; ----
;; (run markdown?)
;;
;; 参数
;; ----
;; markdown : 执行态是否带计划全文（#f 表示仅有步骤无全文）。
;;
;; 返回值
;; ----
;; 通过 session 过程查询：handler、active、sends、widgets。
;; active 为暂停后的活动工具集合，sends 为本次发出的会话消息类型列表，
;; widgets 为随 render! 同步的前台回看快照表。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii list)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode state)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (make-session markdown)
  (let ((active (vector '("edit" "read" "question")))
        (sends (vector '()))
        (widgets (vector '()))
       ) ;
    (let ((extra
            (list (cons 'branch-entries (lambda () '()))
              (cons 'get-active-tools (lambda () (vector-ref active 0)))
              (cons 'set-active-tools! (lambda (names) (vector-set! active 0 names)))
              (cons 'append-state! (lambda args #t))
              (cons 'send-message!
                (lambda (type . rest)
                  (vector-set! sends 0 (append (vector-ref sends 0) (list type)))
                ) ;lambda
              ) ;cons
              (cons 'send-user-message! (lambda args #t))
              (cons 'ui
                (lambda (key . args)
                  (case key
                   ((preview) #t)
                   ((custom) (and (equal? (car args) "questionnaire") (vector 0)))
                   ((widget)
                    (vector-set! widgets
                      0
                      (cons (cons (car args) (cadr args)) (vector-ref widgets 0))
                    ) ;vector-set!
                   ) ;
                   (else #f)
                  ) ;case
                ) ;lambda
              ) ;cons
            ) ;list
          ) ;extra
         ) ;
      (let ((handler (make-plan-session (make-extension-context :extra extra) #t)))
        (handler 'agent_end
          (list
            (cons 'messages
              (list
                (pi-assistant-message (list (pi-text-block (if markdown
                                                             "## Plan\nPlan:\n1. Inspect\n2. Report"
                                                             "Plan:\n1. Inspect\n2. Report"
                                                           ) ;if
                                            ) ;pi-text-block
                                      ) ;list
                ) ;pi-assistant-message
              ) ;list
            ) ;cons
          ) ;list
        ) ;handler
        (lambda (op)
          (case op
           ((handler) handler)
           ((active) (vector-ref active 0))
           ((sends) (vector-ref sends 0))
           ((widgets) (vector-ref widgets 0))
          ) ;case
        ) ;lambda
      ) ;let
    ) ;let
  ) ;let
) ;define

;; 哨兵参数触发暂停重新规划：恢复只读工具、发送待办卡与重新规划提示
;; （进入执行态时已发送 plan-todo-list 与 plan-mode-execute，暂停追加待办卡与提示）
(let ((session (make-session #t)))
  ;; 执行态期间前台回看的计划全文快照随 widget 事件同步
  (check (assoc "plan-mode-preview" (session 'widgets))
    =>
    '("plan-mode-preview" "## Plan" "Plan:" "1. Inspect" "2. Report")
  ) ;check
  ((session 'handler) 'toggle plan-replan-arg)
  (check (member "edit" (session 'active)) => '("edit" "read" "question"))
  (check (member "read" (session 'active)) => '("read" "question"))
  (check (session 'sends)
    =>
    '("plan-todo-list" "plan-mode-execute" "plan-todo-list" "plan-mode-replan")
  ) ;check
  ;; 暂停回到规划态后，前台回看快照不再提供执行预览
  (check (assoc "plan-mode-preview" (session 'widgets))
    =>
    '("plan-mode-preview" . #f)
  ) ;check
) ;let

;; 无计划头部、仅有步骤正文的执行态仍可暂停重新规划
(let ((session (make-session #f)))
  (check (assoc "plan-mode-preview" (session 'widgets))
    =>
    '("plan-mode-preview" "Plan:" "1. Inspect" "2. Report")
  ) ;check
  ((session 'handler) 'toggle plan-replan-arg)
  (check (session 'sends)
    =>
    '("plan-todo-list" "plan-mode-execute" "plan-todo-list" "plan-mode-replan")
  ) ;check
) ;let

;; 非哨兵的普通正文在执行态下保持原有发送语义（进入新的规划态）
(let ((session (make-session #t)))
  ((session 'handler) 'toggle "继续细化")
  (check (member "edit" (session 'active)) => '("edit" "read" "question"))
  (check (member "read" (session 'active)) => '("read" "question"))
  (check (member "plan-mode-replan" (session 'sends)) => #f)
) ;let

(check-report)

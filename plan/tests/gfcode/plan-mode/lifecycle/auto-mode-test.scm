;; auto-mode
;; --plan --auto 与 /plan --auto 的自动规划执行：跳过预览与决策菜单。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag (auto #f))
;;
;; 参数
;; ----
;; ctx : extension-context
;; flag : boolean 是否以规划态启动。
;; auto : boolean 可选，为真时以自动模式新建规划态。
;;
;; 返回值
;; ----
;; /plan --auto [任务] 识别开头独立的 --auto 标记并开启自动模式，进入规划态时
;; 排除 questionnaire，生成有效计划后不预览、不问卷，直接执行；自动模式仅在
;; 本次规划生效，阶段转换后失效。规划态状态栏文案区分普通规划（📝 plan）与
;; 自动规划（📝 autoplan），阶段转换时同步刷新。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

;; /plan --auto 任务：识别开头的 --auto 标记并开启自动模式，
;; 进入规划态时排除 questionnaire，生成计划后不预览、不问卷，直接执行。
(let* ((active '("edit" "read" "extra" "questionnaire"))
       (user-sends '())
       (sends '())
       (previews 0)
       (questionnaires 0)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda (type . rest) (set! sends (append sends (list type))))
           ) ;cons
           (cons 'send-user-message!
             (lambda (text mode trigger) (set! user-sends (append user-sends (list text))))
           ) ;cons
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(0))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       ;; 以自动模式新建会话（flag #t，auto #t）
       (handler (make-plan-session (make-extension-context :extra extra) #t #t))
      ) ;
  ;; 自动模式进入规划态时排除 questionnaire
  (check (member "questionnaire" active) => #f)
  ;; /plan --auto 实现登录：--auto 不作为正文，仅发送任务本身
  (handler 'toggle "--auto 实现登录")
  (check user-sends => '("实现登录"))
  ;; 生成有效计划后不预览、不问卷，直接执行
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect"))
                :stop-reason "stop"
              ) ;pi-assistant-message
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 0)
  (check questionnaires => 0)
  (check sends => '("plan-todo-list" "plan-mode-execute"))
) ;let*

;; /plan --auto 无任务正文：仅开启自动模式，不发送消息
(let* ((active '("edit" "read" "questionnaire"))
       (user-sends '())
       (sends '())
       (previews 0)
       (questionnaires 0)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda (type . rest) (set! sends (append sends (list type))))
           ) ;cons
           (cons 'send-user-message!
             (lambda (text mode trigger) (set! user-sends (append user-sends (list text))))
           ) ;cons
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(0))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       ;; 非自动启动的会话：通过 /plan --auto 在运行时开启自动模式
       (handler (make-plan-session (make-extension-context :extra extra) #f))
      ) ;
  (check-true (equal? active '("edit" "read" "questionnaire")))
  (handler 'toggle "--auto")
  (check user-sends => '())
  ;; 运行时开启自动模式同样排除 questionnaire
  (check (member "questionnaire" active) => #f)
  ;; 生成有效计划后自动执行，不预览、不问卷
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

;; 自动模式不跨阶段延续：执行完成后再次进入规划态时不再自动执行，
;; 恢复为预览 + 决策问卷的普通流程。
(let* ((active '("edit" "read" "extra" "questionnaire"))
       (sends '())
       (previews 0)
       (questionnaires 0)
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
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(1))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t #t))
      ) ;
  ;; 第一轮：自动模式生成计划后直接执行
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Do")) :stop-reason "stop")
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check sends => '("plan-todo-list" "plan-mode-execute"))
  ;; 执行完成回到普通态：阶段转换后 auto? 已失效
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "[DONE:1]")) :stop-reason "stop")
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  ;; 再次进入规划态：恢复普通流程，预览并弹问卷（选 Exit 仅退出）
  (handler 'toggle '())
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Redo"))
                :stop-reason "stop"
              ) ;pi-assistant-message
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 1)
  (check questionnaires => 1)
) ;let*

;; 状态栏文案：自动规划态显示 "📝 autoplan"，普通规划态显示 "📝 plan"，
;; 进入执行态显示进度，退出后清除；运行时 /plan --auto 切换自动模式也及时刷新。
(let* ((active '("edit" "read" "extra" "questionnaire"))
       (sends '())
       (statuses '())
       (previews 0)
       (questionnaires 0)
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
               (case key
                ((status)
                 (set! statuses (append statuses (list (cons (car args) (cadr args)))))
                ) ;
                ((preview) (set! previews (+ previews 1)) #t)
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(1))
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       ;; 非自动启动的会话：初始为普通态
       (handler (make-plan-session (make-extension-context :extra extra) #f))
      ) ;
  ;; 运行时通过 /plan --auto 任务 切换自动模式：状态栏刷新为 autoplan
  (handler 'toggle "--auto 实现登录")
  (check (assoc "plan-mode" (reverse statuses))
    =>
    '("plan-mode" . "📝 autoplan")
  ) ;check
  ;; 生成有效计划后直接进入执行态：状态栏显示进度 0/1
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Do")) :stop-reason "stop")
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check (assoc "plan-mode" (reverse statuses)) => '("plan-mode" . "📋 0/1"))
  ;; 执行轮开始：置位完成基线，使 DONE 能推进进度
  (handler 'agent_start #f)
  ;; 执行完成回到普通态：状态标记清除（#f）
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "[DONE:1]")) :stop-reason "stop")
        ) ;list
      ) ;cons
    ) ;list
  ) ;handler
  (check (assoc "plan-mode" (reverse statuses)) => '("plan-mode" . #f))
  ;; 阶段转换后 auto? 失效：再次进入规划态恢复普通流程，显示 "📝 plan"
  (handler 'toggle '())
  (check (assoc "plan-mode" (reverse statuses)) => '("plan-mode" . "📝 plan"))
) ;let*

;; 启动期自动模式（gf pi --plan --auto）：会话一进入规划态即显示 autoplan。
(let* ((active '("edit" "read" "extra" "questionnaire"))
       (statuses '())
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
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
       (handler (make-plan-session (make-extension-context :extra extra) #t #t))
      ) ;
  ;; 以自动模式新建会话：初始渲染即为 autoplan
  (check (assoc "plan-mode" (reverse statuses))
    =>
    '("plan-mode" . "📝 autoplan")
  ) ;check
) ;let*

(check-report)

;; make-plan-session
;; 创建规划态会话事件处理器。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag)
;;
;; 参数
;; ----
;; ctx : extension-context
;; 扩展宿主上下文，提供活动工具、分支条目与 UI 接口。
;;
;; flag : boolean
;; 是否以规划态启动会话。
;;
;; 返回值
;; ----
;; procedure
;; 接收 (event payload) 的事件处理过程，驱动规划、执行与恢复流程。
;; toggle 事件携带命令参数（/plan 后的正文）：非空白时进入或保持规划态并将正文
;; 作为第一条用户消息发送，不预览旧计划、不退出；仅空白时维持原有切换语义。
;; 生成有效计划或手动 /plan 时先预览 plan.md，再进入决策：
;; 宿主支持 questionnaire 时用单题问卷（三个固定选项加自定义输入）替换菜单，
;; Execute 执行、Exit 仅退出、Stay 留在规划态、自定义输入直接细化；
;; 不支持的宿主回退到选择菜单与独立编辑器。预览高度自适应终端行数：
;; plan.md 默认自动选择半屏或全屏（半屏放不下正文时直接用全屏），
;; 按 Tab 后转为手动在半屏/全屏两档间切换。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (exercise preview continue? choice edit)
  (let* ((active '("edit" "read" "extra"))
         (sends '())
         (menus 0)
         (previews 0)
         (notice #f)
         (extra
           (list (cons 'branch-entries (lambda () '()))
             (cons 'get-active-tools (lambda () active))
             (cons 'set-active-tools! (lambda (names) (set! active names)))
             (cons 'append-state! (lambda args #t))
             (cons 'send-message!
               (lambda args (set! sends (append sends (list (car args)))))
             ) ;cons
             (cons 'send-user-message!
               (lambda (text mode trigger) (set! sends (append sends (list text))))
             ) ;cons
             (cons 'ui
               (lambda (key . args)
                 (case key
                  ((preview) (set! previews (+ previews 1)) preview)
                  ((select) (set! menus (+ menus 1)) choice)
                  ((editor) edit)
                  ((notify) (set! notice (car args)))
                  (else #f)
                 ) ;case
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;extra
         (handler (make-plan-session (make-extension-context :extra extra) #t))
        ) ;
    (define (end text)
      (handler 'agent_end
        (list
          (cons 'messages (list (pi-assistant-message (list (pi-text-block text)))))
        ) ;list
      ) ;handler
    ) ;define
    (check active => '("read"))
    (end "Plan:\n1. Examine README")
    (check previews => 1)
    (check menus => (if (and preview continue?) 1 0))
    (when (and preview continue? (equal? choice "Execute the plan (track progress)"))
      (check-true (equal? active '("edit" "read" "extra")))
    ) ;when
    (when (and preview continue? (equal? choice "Exit plan mode without executing"))
      (check-true (equal? active '("edit" "read" "extra")))
    ) ;when
    (handler 'todos '())
    (when (and preview continue? (equal? choice "Execute the plan (track progress)"))
      (check notice => "1. ☐ Examine README")
    ) ;when
    sends
  ) ;let*
) ;define

;; Execute：预览 -> 菜单 -> 执行，恢复工具权限并发送执行消息
(check (exercise #t #t "Execute the plan (track progress)" #f)
  =>
  '("plan-todo-list" "plan-mode-execute")
) ;check

;; Exit：仅退出规划态，清空待办
(check (exercise #t #t "Exit plan mode without executing" #f) => '())

;; Stay：留在规划态，不发执行消息
(check (exercise #t #t "Stay in plan mode" #f) => '())

;; Refine：发送细化文本并刷新待办卡
(check (exercise #t #t "Refine the plan" "  use blue  ")
  =>
  '("plan-todo-list" "use blue")
) ;check
(check (exercise #t #t "Refine the plan" "  ") => '())
(check (exercise #t #t "Refine the plan" #f) => '())

;; 预览取消（Esc）：不进入菜单，保持规划态
(check (exercise #f #f #f #f) => '())

;; 问卷决策：宿主支持 questionnaire 时用单题问卷替换菜单。
;; answer 为选项索引（0/1/2）或自定义文本；cancel 模拟取消返回 #f。

(define (exercise-questionnaire preview answer)
  (let* ((active '("edit" "read" "extra"))
         (sends '())
         (previews 0)
         (questionnaires 0)
         (notice #f)
         (extra
           (list (cons 'branch-entries (lambda () '()))
             (cons 'get-active-tools (lambda () active))
             (cons 'set-active-tools! (lambda (names) (set! active names)))
             (cons 'append-state! (lambda args #t))
             (cons 'send-message!
               (lambda args (set! sends (append sends (list (car args)))))
             ) ;cons
             (cons 'send-user-message!
               (lambda (text mode trigger) (set! sends (append sends (list text))))
             ) ;cons
             (cons 'ui
               (lambda (key . args)
                 (case key
                  ((preview) (set! previews (+ previews 1)) preview)
                  ((has-questionnaire) #t)
                  ((questionnaire)
                   (set! questionnaires (+ questionnaires 1))
                   (if answer (vector answer) #f)
                  ) ;
                  ((notify) (set! notice (car args)))
                  (else #f)
                 ) ;case
               ) ;lambda
             ) ;cons
           ) ;list
         ) ;extra
         (handler (make-plan-session (make-extension-context :extra extra) #t))
        ) ;
    (define (end text)
      (handler 'agent_end
        (list
          (cons 'messages (list (pi-assistant-message (list (pi-text-block text)))))
        ) ;list
      ) ;handler
    ) ;define
    (check active => '("read"))
    (end "Plan:\n1. Examine README")
    (check previews => 1)
    (when preview
      (check questionnaires => 1)
      (cond
       ((and (integer? answer) (= answer 0))
        (check-true (equal? active '("edit" "read" "extra")))
       ) ;
       ((and (integer? answer) (= answer 1))
        (check-true (equal? active '("edit" "read" "extra")))
       ) ;
      ) ;cond
      (handler 'todos '())
      (when (and (integer? answer) (= answer 0))
        (check notice => "1. ☐ Examine README")
      ) ;when
    ) ;when
    sends
  ) ;let*
) ;define

;; 问卷选择 Execute：预览 -> 问卷 -> 执行
(check (exercise-questionnaire #t 0) => '("plan-todo-list" "plan-mode-execute"))

;; 问卷选择 Exit：仅退出规划态
(check (exercise-questionnaire #t 1) => '())

;; 问卷选择 Stay：留在规划态，不发执行消息
(check (exercise-questionnaire #t 2) => '())

;; 问卷自定义文本：直接细化计划，不再打开编辑器
(check (exercise-questionnaire #t "  use blue  ")
  =>
  '("plan-todo-list" "use blue")
) ;check

;; 问卷取消：保留规划和只读限制，不细化、不执行
(check (exercise-questionnaire #t #f) => '())

;; 预览取消：不弹问卷，保持规划态
(check (exercise-questionnaire #f #f) => '())

;; 普通规划态：无待办时 /plan 直接退出
(let* ((active '("edit" "read" "extra"))
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui (lambda (key . args) #f))
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  (check active => '("read"))
  ;; 尚无计划：/plan 直接退出到 normal 态，恢复工具
  (handler 'toggle '())
  (check active => '("edit" "read" "extra"))
  (handler 'todos '())
) ;let*

;; 手动 /plan：已有计划时走预览 -> 菜单，选择 Exit 仅退出
(let* ((active '("edit" "read" "extra"))
       (sends '())
       (previews 0)
       (menus 0)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message!
             (lambda args (set! sends (append sends (list (car args)))))
           ) ;cons
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((select) (set! menus (+ menus 1)) "Exit plan mode without executing")
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect file"))))
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 1)
  (check menus => 1)
  ;; Exit 后状态清空，恢复全部工具
  (check-true (equal? active '("edit" "read" "extra")))
  ;; 此时再手动 /plan（normal 态无计划）会重新进入规划态
  (handler 'toggle '())
  (check-true (equal? active '("read")))
) ;let*

;; /plan 带正文：从 normal 态进入规划态并发送正文作为第一条用户消息
(let* ((active '("edit" "read" "extra"))
       (sends '())
       (user-sends '())
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message!
             (lambda args (set! user-sends (append user-sends (list (car args)))))
           ) ;cons
           (cons 'ui (lambda (key . args) #f))
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #f))
      ) ;
  ;; normal 态带正文：进入规划态并发送一次正文
  (handler 'toggle "分析登录流程")
  (check-true (equal? active '("read")))
  (check user-sends => '("分析登录流程"))
  ;; 再次带正文（已在规划态）：保持规划态，直接发送，不预览旧计划
  (handler 'toggle "补充异常处理")
  (check-true (equal? active '("read")))
  (check user-sends => '("分析登录流程" "补充异常处理"))
  ;; 仅空白参数等同无参数：规划态无计划时退出
  (handler 'toggle "   ")
  (check-true (equal? active '("edit" "read" "extra")))
) ;let*

;; /plan 带多词正文：保留内部空格
(let* ((active '("edit" "read" "extra"))
       (user-sends '())
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message!
             (lambda args (set! user-sends (append user-sends (list (car args)))))
           ) ;cons
           (cons 'ui (lambda (key . args) #f))
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #f))
      ) ;
  (handler 'toggle "review the login flow")
  (check user-sends => '("review the login flow"))
  (check-true (equal? active '("read")))
) ;let*

;; /plan 带正文且已有计划：保持规划态并发送正文，不触发预览菜单
(let* ((active '("edit" "read" "extra"))
       (user-sends '())
       (previews 0)
       (menus 0)
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message!
             (lambda args (set! user-sends (append user-sends (list (car args)))))
           ) ;cons
           (cons 'ui
             (lambda (key . args)
               (case key
                ((preview) (set! previews (+ previews 1)) #t)
                ((select) (set! menus (+ menus 1)) "Stay in plan mode")
                (else #f)
               ) ;case
             ) ;lambda
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #t))
      ) ;
  ;; 先生成一份计划
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Inspect file"))))
      ) ;cons
    ) ;list
  ) ;handler
  (check previews => 1)
  (check menus => 1)
  (check-true (equal? active '("read")))
  ;; 已有计划时带正文输入 /plan：不预览、不弹菜单，直接发送正文
  (handler 'toggle "细化第一步")
  (check previews => 1)
  (check menus => 1)
  (check user-sends => '("细化第一步"))
  (check-true (equal? active '("read")))
) ;let*

(check-report)

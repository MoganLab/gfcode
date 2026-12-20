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
;; 生成有效计划或手动 /plan 时先预览 plan.md，再进入决策问卷：
;; 单题问卷提供三个固定选项加自定义输入，Execute 执行、Exit 仅退出、
;; Stay 留在规划态、自定义输入直接细化，取消则保持规划态。
;; 预览高度自适应终端行数：plan.md 默认自动选择半屏或全屏（半屏放不下正文时
;; 直接用全屏），按 Tab 后转为手动在半屏/全屏两档间切换。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (only (liii path)
    path-parent
    path->string
    path-dir?
    path-read-text
    path-unlink
    path-write-text
  ) ;only
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (exercise preview answer)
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

;; Execute：预览 -> 问卷 -> 执行，恢复工具权限并发送执行消息
(check (exercise #t 0) => '("plan-todo-list" "plan-mode-execute"))

;; Exit：仅退出规划态，清空待办
(check (exercise #t 1) => '())

;; Stay：留在规划态，不发执行消息
(check (exercise #t 2) => '())

;; 自定义文本：直接细化计划并刷新待办卡
(check (exercise #t "  use blue  ") => '("plan-todo-list" "use blue"))

;; 自定义空白：问卷不允许空提交，此处仅验证 refine-plan! 对空白不发送
(check (exercise #t "  ") => '())

;; 问卷取消：保留规划和只读限制，不细化、不执行
(check (exercise #t #f) => '())

;; 预览取消（Esc）：不弹问卷，保持规划态
(check (exercise #f #f) => '())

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

;; 手动 /plan：已有计划时走预览 -> 问卷，选择 Exit（索引 1）仅退出
(let* ((active '("edit" "read" "extra"))
       (sends '())
       (previews 0)
       (questionnaires 0)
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
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(1))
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
  (check questionnaires => 1)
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

;; /plan 带正文且已有计划：保持规划态并发送正文，不触发预览问卷
(let* ((active '("edit" "read" "extra"))
       (user-sends '())
       (previews 0)
       (questionnaires 0)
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
                ((questionnaire) (set! questionnaires (+ questionnaires 1)) #(2))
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
  (check questionnaires => 1)
  (check-true (equal? active '("read")))
  ;; 已有计划时带正文输入 /plan：不预览、不弹问卷，直接发送正文
  (handler 'toggle "细化第一步")
  (check previews => 1)
  (check questionnaires => 1)
  (check user-sends => '("细化第一步"))
  (check-true (equal? active '("read")))
) ;let*

(define decision 2)

(define last-preview #f)

(define saved #f)

(define (file-session entries)
  (define extra
    (list (cons 'branch-entries (lambda () entries))
      (cons 'get-active-tools (lambda () '("read" "edit")))
      (cons 'set-active-tools! (lambda args #t))
      (cons 'send-message! (lambda args #t))
      (cons 'append-state! (lambda (key data) (set! saved data)))
      (cons 'ui
        (lambda (key . args)
          (case key
           ((preview) (set! last-preview args) #t)
           ((questionnaire) (vector decision))
           (else #f)
          ) ;case
        ) ;lambda
      ) ;cons
    ) ;list
  ) ;define
  (make-plan-session (make-extension-context :extra extra) #t)
) ;define

(define (finish-turn handler text)
  (let ((msg (pi-assistant-message (list (pi-text-block text)) :stop-reason "stop")))
    (handler 'agent_end (list (cons 'messages (list msg))))
  ) ;let
) ;define

(let ((a (file-session '())) (b (file-session '())))
  (finish-turn a "Still investigating")
  (check (a 'plan-file #f) => #f)
  (finish-turn a "# 计划\n\nPlan:\n1. Inspect")
  (check last-preview => '("plan.md" ("# 计划" "" "Plan:" "1. Inspect")))
  (finish-turn b "Plan:\n1. Other")
  (let* ((fa (a 'plan-file #f))
         (fb (b 'plan-file #f))
         (da (path-parent fa))
         (db (path-parent fb))
        ) ;
    (check (path-dir? da) => #t)
    (check (equal? (path->string da) (path->string db)) => #f)
    (check (path-read-text fa) => "# 计划\n\nPlan:\n1. Inspect")
    (finish-turn a "Plan:\n1. Refined")
    (check (path->string (a 'plan-file #f)) => (path->string fa))
    (check (path-read-text fa) => "Plan:\n1. Refined")
    (check (path-read-text fb) => "Plan:\n1. Other")
    (path-unlink fa)
    (a 'toggle "")
    (check (path-read-text fa) => "Plan:\n1. Refined")
    (path-write-text fa "outdated")
    (a 'toggle "")
    (check (path-read-text fa) => "Plan:\n1. Refined")
    (let ((entries (list (list '("type" . "custom") '("customType"
                                                      . "plan-mode") (cons "data" saved))
                   ) ;list
          ) ;entries
         ) ;
      (set! decision 1)
      (a 'toggle "")
      (check (a 'plan-file #f) => #f)
      (check (path-dir? da) => #f)
      (check (path-dir? db) => #t)
      (let ((restored (file-session entries)))
        (check (restored 'plan-file #f) => #f)
        (set! decision 2)
        (restored 'toggle "")
        (check (path-read-text (restored 'plan-file #f)) => "Plan:\n1. Refined")
        (set! decision 1)
        (restored 'toggle "")
      ) ;let
    ) ;let
    (set! decision 0)
    (b 'toggle "")
    (check (path-dir? db) => #t)
    (b 'agent_start '())
    (finish-turn b "[DONE:1]")
    (check (b 'plan-file #f) => #f)
    (check (path-dir? db) => #f)
  ) ;let*
) ;let
;; model_select 阶段固定：执行中确认 /model 后清除临时覆盖并固定用户选择，后续 before_agent_start、
;; 进度更新与自动续轮不再用阶段默认链或规划前模型覆盖；阶段转换（退出或重新规划）重置固定。
(let* ((chain-calls '())
       (model-calls '())
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () '("read")))
           (cons 'set-active-tools! (lambda args #t))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
           (cons 'set-request-chain!
             (lambda (id) (set! chain-calls (append chain-calls (list (list 'chain id)))))
           ) ;cons
           (cons 'set-request-model!
             (lambda (m) (set! model-calls (append model-calls (list (list 'model m)))))
           ) ;cons
           (cons 'get-request-model (lambda () '("stub" . "A")))
           (cons 'ui
             (lambda (key . args) (case key ((preview) #t) ((questionnaire) #(0)) (else #f)))
           ) ;cons
         ) ;list
       ) ;extra
       (handler (make-plan-session (make-extension-context :extra extra) #f))
      ) ;
  ;; 进入规划态：正常 → planning，阶段切换重新选链（本测试无 config-dir，链为 #f，
  ;; 规划态下 set-model 仅清覆盖）
  (handler 'toggle "task")
  ;; 规划生成计划并决策执行：planning → executing，阶段切换恢复规划前模型 stub/A
  (handler 'agent_end
    (list
      (cons 'messages
        (list (pi-assistant-message (list (pi-text-block "Plan:\n1. Do"))))
      ) ;cons
    ) ;list
  ) ;handler
  (check-true
    (and (member (list 'model '("stub" . "A")) model-calls) #t)
  ) ;check-true
  (set! model-calls '())
  ;; 执行阶段用户确认 /model：清除临时覆盖并固定为手动选择
  (handler 'model_select (list (cons 'provider "other") (cons 'model-id "B")))
  (check-true (and (member (list 'model #f) model-calls) #t))
  (set! model-calls '())
  ;; 后续 before_agent_start、turn_end/agent_end 与自动续轮不再恢复规划前模型，
  ;; 手动选择在该阶段内持续生效
  (handler 'before_agent_start (list (cons 'system-prompt "")))
  (handler 'agent_start '())
  (handler 'turn_end
    (list
      (cons 'message (pi-assistant-message (list (pi-text-block "[DONE:1]"))))
    ) ;list
  ) ;handler
  (handler 'agent_end
    (list
      (cons 'messages (list (pi-assistant-message (list (pi-text-block "[DONE:1]")))))
    ) ;list
  ) ;handler
  (check (member (list 'model '("stub" . "A")) model-calls) => #f)
  ;; 退出执行回到普通态：阶段转换重置手动选择（再次允许清覆盖）
  (handler 'turn_end
    (list
      (cons 'message (pi-assistant-message (list (pi-text-block "[DONE:2]"))))
    ) ;list
  ) ;handler
  (handler 'agent_end
    (list
      (cons 'messages (list (pi-assistant-message (list (pi-text-block "[DONE:2]")))))
    ) ;list
  ) ;handler
  (check-true (and (member (list 'model #f) model-calls) #t))
) ;let*

(check-report)

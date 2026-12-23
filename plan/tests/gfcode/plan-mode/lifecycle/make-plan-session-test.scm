;; make-plan-session
;; 创建规划态会话事件处理器。
;;
;; 语法
;; ----
;; (make-plan-session ctx flag (auto #f))
;;
;; 参数
;; ----
;; ctx : extension-context
;; 扩展宿主上下文，提供活动工具、分支条目与 UI 接口。
;;
;; flag : boolean
;; 是否以规划态启动会话。
;; auto : boolean 可选，默认 #f。为真时以自动模式新建规划态：
;; 进入规划态时排除 question 工具，提示词要求不主动提问，
;; 生成有效计划后跳过预览与决策问卷，直接执行；阶段转换后失效。
;;
;; 返回值
;; ----
;; procedure
;; 接收 (event payload) 的事件处理过程，驱动规划、执行与恢复流程。
;; toggle 事件携带命令参数（/plan 后的正文）：/plan [--auto] [--quit] [任务] [--do]
;; 识别正文开头独立的 --quit、--auto 与 --do 标记，剩余文本作为任务正文发送；
;; --quit 退出规划阶段；--auto 切换到自动规划态（排除 question、提示词
;; 不主动提问、生成有效计划后直接执行）；无 --auto 切换到普通规划态。
;; --do 手动预览已保存计划并进入决策菜单；无计划时只提示“计划没有生成”，
;; 不调用模型、不执行；执行态请用无参数 /plan 回看。带任务正文时先进入或切换到
;; 目标模式再发送正文，不预览旧计划、不退出。
;; 仅空白时：从普通态进入规划态，已在规划态则保持——autoplan 同模式保持、
;; plan 同模式有计划走预览决策、plan 无计划保持规划态。
;; 非自动模式下，生成有效计划或手动 /plan 时先预览 plan.md，再进入决策问卷：
;; 决策问卷通过 ui 'custom "questionnaire" (list (vector->list questions))
;; 请求通用问卷组件，不依赖旧的 questionnaire 接口。
;; 单题问卷提供四个固定选项（无自定义输入）：Execute 执行、Exit 仅退出、
;; Stay 留在规划态、Save plan.md as: 另存当前计划全文。选择另存后经
;; ui 'custom "plan-save" (list markdown cwd) 请求另存组件，成功写入后
;; 退出规划态；取消另存则保持规划态。取消问卷也保持规划态。
;; 预览高度自适应终端行数：plan.md 默认自动选择半屏或全屏（半屏放不下正文时
;; 直接用全屏），按 Tab 后转为手动在半屏/全屏两档间切换。
;; 前台预览不可取消（Esc/Ctrl+C 被忽略），只能 Enter 继续；宿主返回 #f 视为取消。

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii string)
  (only (liii path)
    path-parent
    path->string
    path-dir?
    path-read-text
    path-unlink
    path-write-text
    path-join
    path-temp-dir
    path-exists?
    path-mkdir
    path-rmdir
    path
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
                  ((custom)
                   (and (equal? (car args) "questionnaire")
                     (set! questionnaires (+ questionnaires 1))
                     (if answer (vector answer) #f)
                   ) ;and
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
    (check active => '("edit" "read"))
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

;; 问卷取消：保留规划和只读限制，不保存、不执行
(check (exercise #t #f) => '())

;; 预览取消（宿主返回 #f）：不弹问卷，保持规划态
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
  (check active => '("edit" "read"))
  ;; 尚无计划：/plan 保持规划态（新行为：仅切换模式，不退出）
  (handler 'toggle '())
  (check active => '("edit" "read"))
  (handler 'todos '())
) ;let*

;; 普通规划态：/plan --quit 直接退出到 normal 态，恢复工具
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
  ;; 尚无计划：/plan --quit 退出到 normal 态，恢复全部工具
  (handler 'toggle "--quit")
  (check-true (equal? active '("edit" "read" "extra")))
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
  (check-true (equal? active '("edit" "read")))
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
  (check-true (equal? active '("edit" "read")))
  (check user-sends => '("分析登录流程"))
  ;; 再次带正文（已在规划态）：保持规划态，直接发送，不预览旧计划
  (handler 'toggle "补充异常处理")
  (check-true (equal? active '("edit" "read")))
  (check user-sends => '("分析登录流程" "补充异常处理"))
  ;; 仅空白参数等同无参数：规划态无计划时保持规划态（新行为）
  (handler 'toggle "   ")
  (check-true (equal? active '("edit" "read")))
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
  (check-true (equal? active '("edit" "read")))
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
  (check-true (equal? active '("edit" "read")))
  ;; 已有计划时带正文输入 /plan：不预览、不弹问卷，直接发送正文
  (handler 'toggle "细化第一步")
  (check previews => 1)
  (check questionnaires => 1)
  (check user-sends => '("细化第一步"))
  (check-true (equal? active '("edit" "read")))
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
           ((custom) (and (equal? (car args) "questionnaire") (vector decision)))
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

;; 问卷返回空向量 #()：视为取消，保持规划态不抛异常
(let* ((active '("edit" "read" "extra"))
       (extra
         (list (cons 'branch-entries (lambda () '()))
           (cons 'get-active-tools (lambda () active))
           (cons 'set-active-tools! (lambda (names) (set! active names)))
           (cons 'append-state! (lambda args #t))
           (cons 'send-message! (lambda args #t))
           (cons 'send-user-message! (lambda args #t))
           (cons 'ui
             (lambda (key . args) (case key ((preview) #t) ((custom) #()) (else #f)))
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
  (check active => '("edit" "read"))
) ;let*

(check-report)

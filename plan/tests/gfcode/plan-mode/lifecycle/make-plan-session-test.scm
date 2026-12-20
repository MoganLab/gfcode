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
;; 生成有效计划或手动 /plan 时先预览 plan.md，再进入决策菜单：
;; Execute 执行、Exit 仅退出、Stay 留在规划态、Refine 细化。
;; 预览高度自适应终端行数：plan.md 默认自动选择半屏或全屏（半屏放不下正文时
;; 直接用全屏），按 Tab 后转为手动在半屏/全屏两档间切换。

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

(check-report)

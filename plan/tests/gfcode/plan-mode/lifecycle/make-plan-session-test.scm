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

(set! *load-path* (append '("../code" "../agent" "../ai") *load-path*))
(import (scheme base)
  (liii check)
  (liii pi ai message)
  (liii pi code core extensions)
  (gfcode plan-mode lifecycle)
) ;import
(check-set-mode! 'report-failed)

(define (exercise choice edit)
  (let* ((active '("edit" "read" "extra"))
         (sends '())
         (menus 0)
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
    (end "No new plan")
    (check menus => 1)
    (check active => '("read"))
    (handler 'toggle '())
    (check active => '("edit" "read" "extra"))
    (handler 'todos '())
    (check notice => "No todos.")
    sends
  ) ;let*
) ;define
(check (exercise "Refine the plan" "  use blue  ")
  =>
  '("plan-todo-list" "use blue")
) ;check
(check (exercise "Refine the plan" "  ") => '())
(check (exercise "Refine the plan" #f) => '())
(check (exercise "Stay in plan mode" #f) => '())
(check (exercise #f #f) => '())

(check-report)

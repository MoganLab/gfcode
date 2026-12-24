;; pi-app-try-plan-control!
;; 规划态且队列忙碌时，前台把 /plan、/plan --auto、/plan --quit 解析为控制指令
;; 写入规划控制通道，不派发到 worker；返回 #t 表示已接管。空闲或非规划态返回 #f
;; 交常规路径。
;;
;; 语法
;; ----
;; (pi-app-try-plan-control! app command args)
;;
;; 参数
;; ----
;; app : pi-app?
;; command : extension-command-def?
;; args : string?
;;
;; 返回值
;; ----
;; #t 表示前台已接管（--do 仅提示等待，不写控制通道）；#f 表示交常规路径。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii tui)
  (liii pi agent queue)
  (liii pi code core extensions)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-submit)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive plan-control)
) ;import
(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32))
) ;define

(define (plan-command)
  (make-extension-command-def "/plan" "plan" (lambda args #t))
) ;define

;; 标记 app 为规划态：向扩展 UI 状态注入 plan-mode 状态栏文案

(define (mark-planning! app)
  (handle-extension-ui! app 'status "plan-mode" %plan-mode-status-manual)
) ;define

(define (plan-status app)
  (extension-ui-state-ref (%pi-app-extension-ui app) 'status "plan-mode")
) ;define

;; 非规划态或空闲：不接管，回退常规路径
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (check (pi-app-try-plan-control! app (plan-command) "") => #f)
) ;let*

(let* ((app (make-app)) (q (pi-app-queue app)))
  (mark-planning! app)
  ;; 空闲：不接管
  (check (pi-app-try-plan-control! app (plan-command) "") => #f)
) ;let*

;; 规划态 + 忙碌 + 无参数 /plan：写入 (switch . #f) 切回 plan，状态栏即时切回 manual
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => '(switch . #f))
  (check (eq? (%pi-app-plan-user-mode app) 'manual) => #t)
  (check-true (string-starts? (plan-status app) "📝 plan"))
  (check-false (string-contains? (plan-status app) "📝 plan --auto"))
  ;; 不派发 worker
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
) ;let*

;; 规划态 + 忙碌 + /plan --auto：写入 (switch . #t) 切到 autoplan，状态栏即时切到 auto
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "--auto") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => '(switch . #t))
  (check (eq? (%pi-app-plan-user-mode app) 'auto) => #t)
  (check-true (string-contains? (plan-status app) "📝 plan --auto"))
) ;let*

;; 控制通道已关闭时，--auto 发送失败：仍接管（#t）但 flash 提示失败而非误导性成功
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (chan-close! (pi-app-plan-control-chan app))
  (check (pi-app-try-plan-control! app (plan-command) "--auto") => #t)
  (check-true (string-contains? (pi-app-flash-message app) "could not be delivered")
  ) ;check-true
  ;; 投递失败不更新状态栏、不改写前台模式
  (check (eq? (%pi-app-plan-user-mode app) #f) => #t)
  (check-true (string-starts? (plan-status app) "📝 plan"))
  (check-false (string-contains? (plan-status app) "📝 plan --auto"))
) ;let*

;; 规划态 + 忙碌 + /plan --quit：写入 (quit)
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "--quit") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => '(quit))
) ;let*

;; 控制通道已关闭时，--quit 发送失败：仍接管（#t）但 flash 提示失败而非误导性成功
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (chan-close! (pi-app-plan-control-chan app))
  (check (pi-app-try-plan-control! app (plan-command) "--quit") => #t)
  (check-true (string-contains? (pi-app-flash-message app) "could not be delivered")
  ) ;check-true
) ;let*

;; /plan --path docs/plan.md：--path 非法选项，报错且无副作用
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (editor-set-text! (pi-app-editor app) "/plan --path docs/plan.md")
  (check (pi-app-try-plan-control! app (plan-command) "--path docs/plan.md")
    =>
    #t
  ) ;check
  ;; 不写控制通道、不投递 follow-up、不派发 worker，保留编辑器原文
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  (check (editor-text (pi-app-editor app)) => "/plan --path docs/plan.md")
  (check-true (string-contains? (pi-app-flash-message app) "Unknown /plan argument")
  ) ;check-true
) ;let*

;; 规划态 + 忙碌 + /plan --do：不派发 worker、不写控制通道或 follow-up，flash 提示等待生成结束
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (editor-set-text! (pi-app-editor app) "/plan --do")
  (check (pi-app-try-plan-control! app (plan-command) "--do") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  (check (editor-text (pi-app-editor app)) => "")
  (check-true (string-contains? (pi-app-flash-message app) "Wait for the current generation")
  ) ;check-true
) ;let*

;; 执行态（📋 plan --do i/n）+ 忙碌 + /plan --auto：后端 switch-mode! 不会切换
;; 模式，前台不应接管或改写状态栏，回退常规路径、保留执行进度文案
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (handle-extension-ui! app 'status "plan-mode" "📋 plan --do 1/3")
  (check (pi-app-try-plan-control! app (plan-command) "--auto") => #f)
  ;; 不写控制通道、不投递 follow-up、不派发 worker
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  ;; 不改写前台模式与状态栏，保留执行进度文案
  (check (eq? (%pi-app-plan-user-mode app) #f) => #t)
  (check-true (string-contains? (plan-status app) "📋 plan --do 1/3"))
) ;let*

;; 执行态 + 忙碌 + /plan --auto <task>：不接管，状态栏仍显示执行进度
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (handle-extension-ui! app 'status "plan-mode" "📋 plan --do 2/3")
  (editor-set-text! (pi-app-editor app) "/plan --auto build the login flow")
  (check (pi-app-try-plan-control! app (plan-command) "--auto build the login flow")
    =>
    #f
  ) ;check
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  (check (eq? (%pi-app-plan-user-mode app) #f) => #t)
  (check-true (string-contains? (plan-status app) "📋 plan --do 2/3"))
) ;let*

;; 执行态 + 忙碌 + /plan --quit：不接管，保留执行进度文案
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (handle-extension-ui! app 'status "plan-mode" "📋 plan --do 3/3")
  (check (pi-app-try-plan-control! app (plan-command) "--quit") => #f)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check (eq? (%pi-app-plan-user-mode app) #f) => #t)
  (check-true (string-contains? (plan-status app) "📋 plan --do 3/3"))
) ;let*

;; 非 /plan 命令：不接管
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app
           (make-extension-command-def "/todos" "todos" (lambda args #t))
           ""
         ) ;pi-app-try-plan-control!
    =>
    #f
  ) ;check
) ;let*

;; 规划态 + 忙碌 + /plan --auto <task>：附加正文非法，报错且无副作用
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (editor-set-text! (pi-app-editor app) "/plan --auto build the login flow")
  (check (pi-app-try-plan-control! app (plan-command) "--auto build the login flow")
    =>
    #t
  ) ;check
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  (check (%pi-app-follow-up-pending app) => '())
  (check (editor-text (pi-app-editor app)) => "/plan --auto build the login flow")
  (check (eq? (%pi-app-plan-user-mode app) #f) => #t)
  (check-true (string-contains? (pi-app-flash-message app) "Unknown /plan argument")
  ) ;check-true
) ;let*

;; 规划态 + 忙碌 + /plan <task>：附加正文非法，报错且无副作用
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (editor-set-text! (pi-app-editor app) "/plan fix the parser")
  (check (pi-app-try-plan-control! app (plan-command) "fix the parser") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (%pi-app-follow-up-pending app) => '())
  (check (editor-text (pi-app-editor app)) => "/plan fix the parser")
  (check-true (string-contains? (pi-app-flash-message app) "Unknown /plan argument")
  ) ;check-true
) ;let*

;; 规划态 + 忙碌 + 合法 /plan --auto：写 switch 切到 auto，不投递 follow-up
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (editor-set-text! (pi-app-editor app) "/plan --auto")
  (check (pi-app-try-plan-control! app (plan-command) "--auto") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => '(switch . #t))
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (editor-text (pi-app-editor app)) => "")
  (check (eq? (%pi-app-plan-user-mode app) 'auto) => #t)
  (check-true (string-contains? (plan-status app) "📝 plan --auto"))
) ;let*

;; 控制通道投递失败：合法 /plan --auto 投递失败时提示失败、不改状态栏
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (chan-close! (pi-app-plan-control-chan app))
  (editor-set-text! (pi-app-editor app) "/plan --auto")
  (check (pi-app-try-plan-control! app (plan-command) "--auto") => #t)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (eq? (%pi-app-plan-user-mode app) #f) => #t)
  (check-true (string-contains? (pi-app-flash-message app) "could not be delivered")
  ) ;check-true
) ;let*

(check-report)

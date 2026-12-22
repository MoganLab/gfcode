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
;; #t 表示已写入控制通道；#f 表示非规划态或空闲，交常规路径。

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
  (handle-extension-ui! app 'status "plan-mode" "📝 plan")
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

;; 规划态 + 忙碌 + 无参数 /plan：写入 (switch . #f) 切回 plan
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => '(switch . #f))
  ;; 不派发 worker
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
) ;let*

;; 规划态 + 忙碌 + /plan --auto：写入 (switch . #t) 切到 autoplan
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "--auto") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => '(switch . #t))
) ;let*

;; 控制通道已关闭时，--auto 发送失败：仍接管（#t）但 flash 提示失败而非误导性成功
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (chan-close! (pi-app-plan-control-chan app))
  (check (pi-app-try-plan-control! app (plan-command) "--auto") => #t)
  (check-true (string-contains? (pi-app-flash-message app) "could not be delivered")
  ) ;check-true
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

;; 规划态 + 忙碌 + /plan --path xxx.md：写入 (path . "xxx.md")，独立于 --auto/--quit
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "--path docs/plan.md")
    =>
    #t
  ) ;check
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f)
    =>
    '(path . "docs/plan.md")
  ) ;check
) ;let*

;; /plan --path 空参数：不发送，flash 提示需要 .md 文件，仍接管
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "--path ") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check-true (string-contains? (pi-app-flash-message app) "--path requires a .md file.")
  ) ;check-true
) ;let*

;; /plan --path 非 .md 后缀：不发送控制消息，flash 提示需要 .md 文件，
;; 保留编辑器原有内容，也不改动后续路径
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (for-each
    (lambda (args)
      (editor-set-text! (pi-app-editor app) (string-append "/plan " args))
      (check (pi-app-try-plan-control! app (plan-command) args) => #t)
      (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
      (check (editor-text (pi-app-editor app)) => (string-append "/plan " args))
      (check (pi-app-flash-message app) => "--path requires a .md file.")
    ) ;lambda
    '("--path notes.txt" "--path   notes.txt   " "--path foo.md.txt"
      "--path .md")
  ) ;for-each
  ;; 带两端空白的合法 .md 路径：trim 后投递
  (editor-set-text! (pi-app-editor app) "/plan --path  docs/a.md  ")
  (check (pi-app-try-plan-control! app (plan-command) "--path  docs/a.md  ")
    =>
    #t
  ) ;check
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f)
    =>
    '(path . "docs/a.md")
  ) ;check
) ;let*

;; /plan --path 与 --auto/--quit 互斥：--path 优先，不写入 switch 或 quit
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "--path a.md") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => '(path . "a.md"))
  ;; 无后续 switch/quit 消息
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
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

;; 规划态 + 忙碌 + /plan --auto <task>：只向 plan-control 发送单条 switch-task 指令，
;; 不向 follow-up-chan 写入，清空编辑器并登记 pending 显示
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (editor-set-text! (pi-app-editor app) "/plan --auto build the login flow")
  (check (pi-app-try-plan-control! app (plan-command) "--auto build the login flow")
    =>
    #t
  ) ;check
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f)
    =>
    '(switch-task #t "build the login flow")
  ) ;check
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f) => #f)
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (%pi-app-follow-up-pending app) => '("build the login flow"))
  (check (editor-text (pi-app-editor app)) => "")
) ;let*

;; 规划态 + 忙碌 + /plan <task>：单通道 switch-task #f 携带任务正文
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (check (pi-app-try-plan-control! app (plan-command) "fix the parser") => #t)
  (check (chan-try-recv! (pi-app-plan-control-chan app) #f)
    =>
    '(switch-task #f "fix the parser")
  ) ;check
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
  (check (%pi-app-follow-up-pending app) => '("fix the parser"))
) ;let*

;; follow-up-chan 已满或已关闭也不影响 switch-task：只走 plan-control 单通道
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (let ((fu (pi-app-follow-up-chan app)))
    (do ((i 0 (+ i 1)))
      ((= i 16))
      (chan-send! fu i 10)
    ) ;do
    (editor-set-text! (pi-app-editor app) "/plan --auto task-a")
    (check (pi-app-try-plan-control! app (plan-command) "--auto task-a") => #t)
    (check (editor-text (pi-app-editor app)) => "")
    (check (%pi-app-follow-up-pending app) => '("task-a"))
    (check (chan-try-recv! (pi-app-plan-control-chan app) #f)
      =>
      '(switch-task #t "task-a")
    ) ;check
    (do ((i 0 (+ i 1)))
      ((= i 16))
      (chan-try-recv! fu #f)
    ) ;do
    (chan-close! fu)
    (check (pi-app-try-plan-control! app (plan-command) "task-b") => #t)
    (check (editor-text (pi-app-editor app)) => "")
    (check (chan-try-recv! (pi-app-plan-control-chan app) #f)
      =>
      '(switch-task #f "task-b")
    ) ;check
  ) ;let
) ;let*

;; 控制通道满时投递带任务切换：不投递任何部分状态，不写 pending、保留编辑器内容
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (let ((pc (pi-app-plan-control-chan app)) (fu (pi-app-follow-up-chan app)))
    (do ((i 0 (+ i 1)))
      ((= i 16))
      (chan-send! pc i 10)
    ) ;do
    (chan-send! fu "existing-task")
    (editor-set-text! (pi-app-editor app) "/plan --auto new-task")
    (check (pi-app-try-plan-control! app (plan-command) "--auto new-task") => #t)
    (check (editor-text (pi-app-editor app)) => "/plan --auto new-task")
    (check (%pi-app-follow-up-pending app) => '())
    (check-true (string-contains? (pi-app-flash-message app) "could not be delivered")
    ) ;check-true
    (do ((i 0 (+ i 1)))
      ((= i 16))
      (chan-try-recv! pc #f)
    ) ;do
    (check (chan-try-recv! pc #f) => #f)
    (check (chan-try-recv! fu #f) => "existing-task")
    (check (chan-try-recv! fu #f) => #f)
  ) ;let
) ;let*

;; 控制通道已关闭时投递带任务切换：不写 follow-up、不写 pending，保留编辑器内容
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (mark-planning! app)
  (chan-close! (pi-app-plan-control-chan app))
  (editor-set-text! (pi-app-editor app) "/plan --auto task-c")
  (check (pi-app-try-plan-control! app (plan-command) "--auto task-c") => #t)
  (check (editor-text (pi-app-editor app)) => "/plan --auto task-c")
  (check (%pi-app-follow-up-pending app) => '())
  (check (chan-try-recv! (pi-app-follow-up-chan app) #f) => #f)
) ;let*

(check-report)

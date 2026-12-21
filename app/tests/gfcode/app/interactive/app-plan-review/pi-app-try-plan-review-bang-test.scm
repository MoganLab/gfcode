;; pi-app-try-plan-review!
;; 执行态无参数 /plan 且队列忙碌时，前台非阻塞打开计划回看；返回与暂停
;; 两选项。预览不可取消（Esc 被忽略），Enter 进入菜单；菜单 Esc 返回对话
;; 不中止后台任务；暂停置位暂停意图并中止当前执行。
;;
;; 语法
;; ----
;; (run scenario)
;;
;; 参数
;; ----
;; scenario : 'busy-back | 'busy-pause | 'idle | 'no-snapshot | 'with-args
;;
;; 返回值
;; ----
;; #t；各场景验证回看接管、菜单选项、暂停意图标志及不接管时的回退。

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
  (gfcode app interactive app-plan-review)
) ;import
(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 90 :height 32))
) ;define

(define (plan-command)
  (make-extension-command-def "/plan" "plan" (lambda args #t))
) ;define

;; 执行态 + 快照 + 队列忙碌：/plan 接管回看，不派发 worker
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-plan-snapshot-set! app '("# 计划" "Plan:" "1. 步骤"))
  (check (pi-app-try-plan-review! app (plan-command) "") => #t)
  (check-true (pi-app-plan-review-active? app))
  (check (chan-try-recv! (pi-app-jobs-chan app) #f) => #f)
  ;; 预览不可取消：Esc 被忽略，回看仍激活，任务不被中止
  (pi-app-handle-input! app 'escape)
  (check-true (pi-app-plan-review-active? app))
  (check-true (pi-queue-busy? q))
  (check-false (%pi-app-plan-pause-pending? app))
  ;; Enter 进入菜单，再 Esc 返回对话（回调收到 #f），仍不中止任务
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'escape)
  (check-false (pi-app-plan-review-active? app))
  (check-true (pi-queue-busy? q))
  (check-false (%pi-app-plan-pause-pending? app))
) ;let*

;; 选择“返回对话”：关闭回看，队列仍忙碌，无暂停意图
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-plan-snapshot-set! app '("# 计划" "Plan:" "1. 步骤"))
  (pi-app-try-plan-review! app (plan-command) "")
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'enter)
  (check-false (pi-app-plan-review-active? app))
  (check-true (pi-queue-busy? q))
  (check-false (%pi-app-plan-pause-pending? app))
) ;let*

;; 选择“暂停”：置位暂停意图并中止当前执行（队列转 cancelling）
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-plan-snapshot-set! app '("# 计划" "Plan:" "1. 步骤"))
  (pi-app-try-plan-review! app (plan-command) "")
  (pi-app-handle-input! app 'enter)
  (pi-app-handle-input! app 'down)
  (pi-app-handle-input! app 'enter)
  (check-false (pi-app-plan-review-active? app))
  (check-true (%pi-app-plan-pause-pending? app))
  (check-true (pi-queue-cancelling? q))
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => 'abort)
) ;let*

;; 队列空闲：不接管，回退常规扩展命令路径
(let* ((app (make-app)))
  (%pi-app-plan-snapshot-set! app '("# 计划"))
  (check (pi-app-try-plan-review! app (plan-command) "") => #f)
  (check-false (pi-app-plan-review-active? app))
) ;let*

;; 无快照：不接管
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (check (pi-app-try-plan-review! app (plan-command) "") => #f)
) ;let*

;; 带参数：不接管（保持原有 /plan <正文> 语义）
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (%pi-app-plan-snapshot-set! app '("# 计划"))
  (check (pi-app-try-plan-review! app (plan-command) "补充内容") => #f)
) ;let*

(check-report)

;; pi-app-plan-review-pause!
;; 回看菜单选择“暂停”时：置位暂停意图标志并向后台任务发出中止信号，
;; 主循环在 agent_settled 后据此提交哨兵参数触发重新规划。队列空闲时
;; 为空操作（不置位、不发信号）。
;;
;; 语法
;; ----
;; (pi-app-plan-review-pause! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; 未指定（when 表达式的结果）。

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

;; 队列忙碌：置位暂停意图并发出 abort 信号，队列转入 cancelling
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-queue-set-busy! q)
  (pi-app-plan-review-pause! app)
  (check-true (%pi-app-plan-pause-pending? app))
  (check-true (pi-queue-cancelling? q))
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => 'abort)
) ;let*

;; 队列空闲：空操作，不置位暂停意图、不发信号
(let* ((app (make-app)) (q (pi-app-queue app)))
  (pi-app-plan-review-pause! app)
  (check-false (%pi-app-plan-pause-pending? app))
  (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
) ;let*

(check-report)

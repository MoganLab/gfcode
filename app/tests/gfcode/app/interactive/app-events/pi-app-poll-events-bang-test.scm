;; pi-app-poll-events!
;; 轮询异步事件通道并分发处理事件以更新应用状态。
;;
;; 语法
;; ----
;; (pi-app-poll-events! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ------
;; any
;; 执行事件消费与界面重绘的副作用。

(import (scheme base)
  (liii check)
  (liii string)
  (liii go)
  (liii tui)
  (liii pi code core session-stats)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive footer)
) ;import

(check-set-mode! 'report-failed)

;; 1. 执行常规事件轮询过程
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (pi-app-poll-events! app)
  (check-true #t)
) ;let

;; 2. 处理 message_usage 事件：累加 token 并驱动 footer 呈现 CHxx.x%
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (ch (pi-app-event-chan app))
       (usage '((input . 100) (output . 50) (cacheRead . 1900) (cacheWrite . 0)))
      ) ;
  (chan-send! ch (list 'message_usage usage))
  (pi-app-poll-events! app)
  (check (pi-session-token-stats-cache-read (pi-app-tokens app)) => 1900)
  (check (pi-session-token-stats-input (pi-app-tokens app)) => 100)
  (check-true (string-contains (pi-footer-stats (%pi-app-footer app)) "CH95.0%"))
) ;let*

;; Review 活动标志生命周期：review_active #t 置位，控制通道有残留指令时
;; agent_settled 清除标志并排空控制通道，避免残留指令污染下一次 Review。
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (ch (pi-app-event-chan app))
       (rc (pi-app-review-control-chan app))
      ) ;
  (chan-send! ch (list 'review_active #t))
  (pi-app-poll-events! app)
  (check-true (%pi-app-review-active? app))
  ;; 预置切换指令
  (chan-try-send! rc (cons 'switch #t))
  ;; 正常结算
  (chan-send! ch '(agent_settled #f))
  (pi-app-poll-events! app)
  (check-false (%pi-app-review-active? app))
  (check (chan-try-recv! rc #f) => #f)

  ;; 异常/中止路径同样清除：再次置位后发送 abort 的 agent_settled
  (chan-send! ch (list 'review_active #t))
  (pi-app-poll-events! app)
  (check-true (%pi-app-review-active? app))
  (chan-try-send! rc (cons 'switch #f))
  (chan-send! ch '(agent_settled #t))
  (pi-app-poll-events! app)
  (check-false (%pi-app-review-active? app))
  (check (chan-try-recv! rc #f) => #f)
) ;let*

;; error 结算路径同样清除 Review 状态：置位后下发 error 事件，
;; 活动标志与控制通道都被清理，避免残留指令污染下一次 Review。
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (ch (pi-app-event-chan app))
       (rc (pi-app-review-control-chan app))
      ) ;
  (chan-send! ch (list 'review_active #t))
  (pi-app-poll-events! app)
  (check-true (%pi-app-review-active? app))
  (chan-try-send! rc (cons 'switch #t))
  (chan-send! ch (list 'error "boom"))
  (pi-app-poll-events! app)
  (check-false (%pi-app-review-active? app))
  (check (chan-try-recv! rc #f) => #f)
) ;let*

(check-report)

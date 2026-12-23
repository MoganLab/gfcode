;; pi-app-reset-review-control!
;; Review 任务结算（正常/异常/中止）时清除活动标志并排空控制通道残留指令。
;;
;; 语法
;; ----
;; (pi-app-reset-review-control! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; unspecified
;; 清除后 review-active? 为 #f，控制通道内不再有任何切换消息；
;; 重复调用或通道已关闭均不抛异常。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive review-control)
  (gfcode app interactive extension-ui-state)
) ;import

(check-set-mode! 'report-failed)

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (rc (pi-app-review-control-chan app))
      ) ;
  (%pi-app-review-active?-set! app #t)
  (chan-try-send! rc (cons 'switch #t))
  (chan-try-send! rc (cons 'switch #f))
  (pi-app-review-control-switch! app #t)
  (pi-app-reset-review-control! app)
  (check-false (%pi-app-review-active? app))
  (check-false (%pi-app-review-user-mode app))
  (check-false (%pi-app-review-round app))
  (check-false (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-mode")
  ) ;check-false
  (check (chan-try-recv! rc #f) => #f)
  ;; 重复调用幂等
  (pi-app-reset-review-control! app)
  (check-false (%pi-app-review-active? app))
  ;; 通道已关闭也不抛异常
  (chan-close! rc)
  (pi-app-reset-review-control! app)
  (check-false (%pi-app-review-active? app))
) ;let*

(check-report)

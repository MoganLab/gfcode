;; pi-app-review-control-chan
;; 获取 Review 专用控制通道字段。
;;
;; 语法
;; ----
;; (pi-app-review-control-chan app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; chan?
;; Review 专用控制通道，审查/修复期间前台写入 /review 与
;; /review --auto 的模式切换指令，interactive 在每轮审查决策点前排空应用。
;; 与规划控制通道相互独立，分别由各自的任务活动标志接管。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check-true (chan? (pi-app-review-control-chan app)))
  ;; 与规划控制通道不是同一通道
  (check-false (eq? (pi-app-review-control-chan app) (pi-app-plan-control-chan app))
  ) ;check-false
  ;; 活动标志默认为 #f
  (check-false (%pi-app-review-active? app))
  ;; 置位与清除
  (%pi-app-review-active?-set! app #t)
  (check-true (%pi-app-review-active? app))
  (%pi-app-review-active?-set! app #f)
  (check-false (%pi-app-review-active? app))
) ;let*

(check-report)

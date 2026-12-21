;; %pi-app-plan-mode-pending / %pi-app-plan-mode-pending-set!
;; 前台临时切换状态字段：空闲态即时提交 /plan、/plan --auto 切换成功投递后置位，
;; 状态栏据此显示 “plan → autoplan” / “autoplan → plan” 过渡态；收到 lifecycle
;; 真实 plan-mode 状态刷新或异常结算后清除。
;;
;; 语法
;; ----
;; (%pi-app-plan-mode-pending app)
;; (%pi-app-plan-mode-pending-set! app value)
;;
;; 参数
;; ----
;; app : pi-app? 交互式应用实例。
;; value : 'to-auto / 'to-plan / #f
;;
;; 返回值
;; ----
;; %pi-app-plan-mode-pending 返回 'to-auto / 'to-plan / #f；初始为 #f。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

;; 初始为 #f
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check (%pi-app-plan-mode-pending app) => #f)
) ;let

;; 置位 'to-auto 与 'to-plan 后可读回；清除回 #f
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (%pi-app-plan-mode-pending-set! app 'to-auto)
  (check (%pi-app-plan-mode-pending app) => 'to-auto)
  (%pi-app-plan-mode-pending-set! app 'to-plan)
  (check (%pi-app-plan-mode-pending app) => 'to-plan)
  (%pi-app-plan-mode-pending-set! app #f)
  (check (%pi-app-plan-mode-pending app) => #f)
) ;let

(check-report)

;; pi-app-plan-sync-from-backend!
;; 接收后台下发的 plan-mode 状态：规划态文案回显同模式时保持；与前台最新选择
;; 相反时不回退（旧事件防回跳）；#f 或执行进度文案表示阶段转换，清除前台模式
;; 并交还后台文案。
;;
;; 语法
;; ----
;; (pi-app-plan-sync-from-backend! app value)
;;
;; 参数
;; ----
;; app : pi-app?
;; value : string? 或 #f
;;
;; 返回值
;; ----
;; unspecified

(import (scheme base)
  (liii check)
  (liii string)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive plan-control)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import

(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 120 :height 24))
) ;define

(define (plan-status app)
  (extension-ui-state-ref (%pi-app-extension-ui app) 'status "plan-mode")
) ;define

;; 无前台选择时：后台 auto 文案直接展示并据此初始化为 auto
(let* ((app (make-app)))
  (pi-app-plan-sync-from-backend! app %plan-mode-status-auto)
  (check (string-contains? (plan-status app) "📝 plan --auto") => #t)
) ;let*

;; 无前台选择时：后台 manual 文案直接展示
(let* ((app (make-app)))
  (pi-app-plan-sync-from-backend! app %plan-mode-status-manual)
  (check (string-starts? (plan-status app) "📝 plan") => #t)
  (check (string-contains? (plan-status app) "📝 plan --auto") => #f)
) ;let*

;; 前台已选 auto：后台回显 auto 时保持后台文案
(let* ((app (make-app)))
  (pi-app-plan-control-switch! app #t)
  (pi-app-plan-sync-from-backend! app %plan-mode-status-auto)
  (check (eq? (%pi-app-plan-user-mode app) 'auto) => #t)
  (check (string-contains? (plan-status app) "📝 plan --auto") => #t)
) ;let*

;; 旧事件防回跳：前台已选 auto，后台迟到 manual 文案不回退
(let* ((app (make-app)))
  (pi-app-plan-control-switch! app #t)
  (pi-app-plan-sync-from-backend! app %plan-mode-status-manual)
  (check (eq? (%pi-app-plan-user-mode app) 'auto) => #t)
  (check (string-contains? (plan-status app) "📝 plan --auto") => #t)
) ;let*

;; 旧事件防回跳：前台已选 manual，后台迟到 auto 文案不回退
(let* ((app (make-app)))
  (pi-app-plan-control-switch! app #f)
  (pi-app-plan-sync-from-backend! app %plan-mode-status-auto)
  (check (eq? (%pi-app-plan-user-mode app) 'manual) => #t)
  (check (string-contains? (plan-status app) "📝 plan --auto") => #f)
  (check (string-starts? (plan-status app) "📝 plan") => #t)
) ;let*

;; 阶段转换：后台下发执行进度文案（📋）清除前台模式并展示进度
(let* ((app (make-app)))
  (pi-app-plan-control-switch! app #t)
  (pi-app-plan-sync-from-backend! app "📋 plan --do 1/3")
  (check-false (%pi-app-plan-user-mode app))
  (check (string-contains? (plan-status app) "📋 plan --do 1/3") => #t)
) ;let*

;; 阶段转换：后台下发 #f 清除前台模式与状态栏
(let* ((app (make-app)))
  (pi-app-plan-control-switch! app #t)
  (pi-app-plan-sync-from-backend! app #f)
  (check-false (%pi-app-plan-user-mode app))
  (check-false (plan-status app))
) ;let*

(check-report)

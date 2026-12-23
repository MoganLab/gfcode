;; pi-app-review-sync-from-backend!
;; 接收后台下发的 review-mode 文案：未选择模式时记录模式与轮次，已选择时
;; 仅同步轮次，不回退用户最新选择；传 #f 移除当前展示。修复期间隐藏。
;;
;; 语法
;; ----
;; (pi-app-review-sync-from-backend! app value)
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
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive review-control)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
) ;import

(check-set-mode! 'report-failed)

(define (make-app)
  (make-pi-app :terminal (make-virtual-terminal :width 120 :height 24))
) ;define

(define (status-text app)
  (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-mode")
) ;define

;; 未选择时：自动后台文案记录 auto 与 round 2
(let* ((app (make-app)))
  (pi-app-review-sync-from-backend! app "🔍 review --auto · round 2")
  (check (eq? (%pi-app-review-user-mode app) 'auto) => #t)
  (check (%pi-app-review-round app) => 2)
  (check-true (string? (status-text app)))
) ;let*

;; 未选择时：手动后台文案记录 manual
(let* ((app (make-app)))
  (pi-app-review-sync-from-backend! app "🔍 review")
  (check (eq? (%pi-app-review-user-mode app) 'manual) => #t)
  (check-true (string? (status-text app)))
) ;let*

;; 已选择时不回退：用户切到手动后收到 auto 文案，仍为 manual，仅同步轮次
(let* ((app (make-app)))
  (pi-app-review-control-switch! app #t)
  (pi-app-review-control-switch! app #f)
  (pi-app-review-sync-from-backend! app "🔍 review --auto · round 5")
  (check (eq? (%pi-app-review-user-mode app) 'manual) => #t)
  (check (%pi-app-review-round app) => 5)
) ;let*

;; #f 移除当前展示
(let* ((app (make-app)))
  (pi-app-review-control-switch! app #t)
  (pi-app-review-sync-from-backend! app #f)
  (check-false (status-text app))
) ;let*

;; 修复期间隐藏 review-mode
(let* ((app (make-app)))
  (pi-app-review-control-switch! app #t)
  (handle-extension-ui! app 'status "review-fix" "🔧 Fix 1/3")
  (pi-app-review-sync-from-backend! app "🔍 review --auto · round 2")
  (check-false (status-text app))
) ;let*

(check-report)

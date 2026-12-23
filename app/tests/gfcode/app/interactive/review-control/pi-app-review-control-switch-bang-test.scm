;; pi-app-review-control-switch!
;; 记录前台用户选择的 Review 模式（'auto / 'manual）并即时同步状态栏：
;; 自动模式在无轮次时初始化为 round 1；修复期间（存在 review-fix 状态）
;; 隐藏 review-mode，保留 🔧 Fix n/total。
;;
;; 语法
;; ----
;; (pi-app-review-control-switch! app auto?)
;;
;; 参数
;; ----
;; app : pi-app?
;; auto? : boolean?，#t 切到 --auto，#f 切到手动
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

;; 手动：记录 manual，状态栏为带反向切换提示的手动文案
(let* ((app (make-app)))
  (pi-app-review-control-switch! app #f)
  (check (eq? (%pi-app-review-user-mode app) 'manual) => #t)
  (check-true (string? (status-text app)))
) ;let*

;; 自动：记录 auto，无轮次时初始化 round 1
(let* ((app (make-app)))
  (pi-app-review-control-switch! app #t)
  (check (eq? (%pi-app-review-user-mode app) 'auto) => #t)
  (check (%pi-app-review-round app) => 1)
  (check-true (string? (status-text app)))
) ;let*

;; 已有轮次不被重置：先同步 round 3，再切手动再切自动仍为 round 3
(let* ((app (make-app)))
  (pi-app-review-control-switch! app #t)
  (pi-app-review-sync-from-backend! app "🔍 review --auto · round 3")
  (pi-app-review-control-switch! app #f)
  (check (eq? (%pi-app-review-user-mode app) 'manual) => #t)
  (check (%pi-app-review-round app) => 3)
  (pi-app-review-control-switch! app #t)
  (check (eq? (%pi-app-review-user-mode app) 'auto) => #t)
  (check (%pi-app-review-round app) => 3)
) ;let*

;; 修复期间切换隐藏 review-mode，保留 Fix 状态
(let* ((app (make-app)))
  (pi-app-review-control-switch! app #t)
  (handle-extension-ui! app 'status "review-fix" "🔧 Fix 1/3")
  (pi-app-review-control-switch! app #f)
  (check (eq? (%pi-app-review-user-mode app) 'manual) => #t)
  (check-false (status-text app))
  (check (extension-ui-state-ref (%pi-app-extension-ui app) 'status "review-fix")
    =>
    "🔧 Fix 1/3"
  ) ;check
) ;let*

(check-report)

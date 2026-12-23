;; pi-app-plan-control-switch!
;; 控制指令投递成功后立即记录目标模式（'auto / 'manual）并写入 plan-mode 状态栏，
;; 文案与 lifecycle 一致，不依赖后台事件到达。
;;
;; 语法
;; ----
;; (pi-app-plan-control-switch! app auto?)
;;
;; 参数
;; ----
;; app : pi-app?
;; auto? : boolean?，#t 切到 autoplan，#f 切回普通 plan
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

;; 切到 auto：记录 auto，状态栏为 autoplan 文案
(let* ((app (make-app)))
  (pi-app-plan-control-switch! app #t)
  (check (eq? (%pi-app-plan-user-mode app) 'auto) => #t)
  (check (string-contains? (plan-status app) "📝 plan --auto") => #t)
) ;let*

;; 切回 manual：记录 manual，状态栏为普通 plan 文案
(let* ((app (make-app)))
  (pi-app-plan-control-switch! app #f)
  (check (eq? (%pi-app-plan-user-mode app) 'manual) => #t)
  (check (string-starts? (plan-status app) "📝 plan") => #t)
  (check (string-contains? (plan-status app) "📝 plan --auto") => #f)
) ;let*

;; 连续切换以最后一次为准
(let* ((app (make-app)))
  (pi-app-plan-control-switch! app #t)
  (pi-app-plan-control-switch! app #f)
  (check (eq? (%pi-app-plan-user-mode app) 'manual) => #t)
  (pi-app-plan-control-switch! app #t)
  (check (eq? (%pi-app-plan-user-mode app) 'auto) => #t)
  (check (string-contains? (plan-status app) "📝 plan --auto") => #t)
) ;let*

(check-report)

;; pi-app-frame-lines Review 模式状态栏
;; 用户切换 Review 模式后状态栏即时反映当前选择：手动为
;; 🔍 review · /review --auto: switch to auto，自动为
;; 🔍 review --auto · round N · /review: switch to manual。模式名称保持原色，
;; 首个 “ · ” 起的后缀以 %fg-dim 弱化并末尾复位；轮次来自后台并随切换保留；
;; 后台旧模式文案不回退用户最新选择，修复期间保留 🔧 Fix n/total。
;;
;; 语法
;; ----
;; (pi-app-frame-lines app)
;;
;; 参数
;; ----
;; app : pi-app? 交互式应用实例。
;;
;; 返回值
;; ----
;; (values list pair) 当前帧的文本行列表与光标坐标。

(import (scheme base)
  (liii check)
  (liii string)
  (liii list)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive views theme)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive review-control)
) ;import
(check-set-mode! 'report-failed)

(define (find-line frame plain-needle)
  (find (lambda (l) (string-contains? (strip-ansi l) plain-needle)) frame)
) ;define

;; 1. 手动模式：模式名称原色，反向切换提示 dim，末尾复位
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-review-control-switch! app #f)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review")))
      (check-true (string? line))
      (check (strip-ansi line) => "🔍 review · /review --auto: switch to auto")
      (check-false (string-contains? line (string-append %fg-dim "🔍 review")))
      (check-true (string-contains? line
                    (string-append %fg-dim " · /review --auto: switch to auto" %ansi-reset)
                  ) ;string-contains?
      ) ;check-true
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 2. 自动模式：模式名称原色，轮次与切换提示 dim
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-review-control-switch! app #t)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review --auto")))
      (check-true (string? line))
      (check (strip-ansi line)
        =>
        "🔍 review --auto · round 1 · /review: switch to manual"
      ) ;check
      (check-false (string-contains? line (string-append %fg-dim "🔍 review --auto"))
      ) ;check-false
      (check-true (string-contains? line
                    (string-append %fg-dim " · round 1 · /review: switch to manual" %ansi-reset)
                  ) ;string-contains?
      ) ;check-true
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 3. 后台下轮次到达时不回退用户选择，仅同步轮次：第 3 轮后台文案后仍为 auto
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-review-control-switch! app #t)
  (handle-extension-ui! app 'status "review-mode" "🔍 review --auto · round 3")
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review --auto")))
      (check-true (string? line))
      (check (strip-ansi line)
        =>
        "🔍 review --auto · round 3 · /review: switch to manual"
      ) ;check
    ) ;let
  ) ;let-values
) ;let*

;; 4. 切回手动保留轮次，再切回自动恢复 round 3
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-review-control-switch! app #t)
  (handle-extension-ui! app 'status "review-mode" "🔍 review --auto · round 3")
  (pi-app-review-control-switch! app #f)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review")))
      (check-true (string? line))
      (check (strip-ansi line) => "🔍 review · /review --auto: switch to auto")
    ) ;let
  ) ;let-values
  (pi-app-review-control-switch! app #t)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review --auto")))
      (check-true (string? line))
      (check (strip-ansi line)
        =>
        "🔍 review --auto · round 3 · /review: switch to manual"
      ) ;check
    ) ;let
  ) ;let-values
) ;let*

;; 5. 后台旧模式文案不覆盖用户已切到的手动：手动后收到 auto 文案仍展示手动
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-review-control-switch! app #t)
  (pi-app-review-control-switch! app #f)
  (handle-extension-ui! app 'status "review-mode" "🔍 review --auto · round 5")
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review")))
      (check-true (string? line))
      (check (strip-ansi line) => "🔍 review · /review --auto: switch to auto")
    ) ;let
    (check-false (find-line frame "round 5"))
  ) ;let-values
) ;let*

;; 6. 修复期间切换不覆盖 🔧 Fix n/total：存在 review-fix 状态时保留 Fix 展示
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-review-control-switch! app #t)
  (handle-extension-ui! app 'status "review-fix" "🔧 Fix 1/3")
  (pi-app-review-control-switch! app #f)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((fix-line (find-line frame "🔧 Fix 1/3")))
      (check-true (string? fix-line))
    ) ;let
    (check-false (find-line frame "switch to manual"))
  ) ;let-values
) ;let*

;; 7. 清理后状态栏消失
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-review-control-switch! app #t)
  (pi-app-reset-review-control! app)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-false (find-line frame "review --auto"))
  ) ;let-values
) ;let*

;; 8. review-mode 配色不影响 plan-mode 状态栏，两者并存各自渲染
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (pi-app-review-control-switch! app #t)
  (handle-extension-ui! app
    'status
    "plan-mode"
    "📝 plan --auto · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
  ) ;handle-extension-ui!
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((review-line (find-line frame "🔍 review --auto"))
          (plan-line (find-line frame "📝 plan --auto"))
         ) ;
      (check-true (string? review-line))
      (check-true (string? plan-line))
      (check-true (string-contains? review-line
                    (string-append %fg-dim " · round 1 · /review: switch to manual" %ansi-reset)
                  ) ;string-contains?
      ) ;check-true
      (check-true (string-contains? plan-line
                    (string-append %fg-dim
                      " · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
                      %ansi-reset
                    ) ;string-append
                  ) ;string-contains?
      ) ;check-true
    ) ;let
  ) ;let-values
) ;let*

(check-report)

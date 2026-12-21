;; 状态栏过渡态渲染：空闲态即时切换 /plan、/plan --auto 投递成功后置位
;; plan-mode-pending，状态栏把模式名前缀改写为 “plan → autoplan” / “autoplan → plan”，
;; 保留原有 “ · ...” 操作提示的 dim 配色与末尾复位。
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
) ;import
(check-set-mode! 'report-failed)

(define %plan-status
  "📝 autoplan · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
) ;define

(define %plan-status2
  "📝 plan · /plan --auto: plan and run without questions or approval · /plan --quit: exit plan mode"
) ;define

(define (find-line frame plain-needle)
  (find (lambda (l) (string-contains? (strip-ansi l) plain-needle)) frame)
) ;define

;; 1. autoplan → plan：pending 为 'to-plan 时状态栏显示 “autoplan → plan” 过渡
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-status)
  (%pi-app-plan-mode-pending-set! app 'to-plan)
  (%pi-app-apply-plan-mode-transition! app)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "autoplan → plan")))
      (check-true (string? line))
      ;; 模式名（首个 “ · ” 前）不在 dim 区段内
      (check-false (string-contains? line (string-append %fg-dim "📝 autoplan → plan"))
      ) ;check-false
      ;; 操作提示以 dim 着色并保留首个分隔符及其后全部文本
      (check-true (string-contains? line
                    (string-append %fg-dim
                      " · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
                      %ansi-reset
                    ) ;string-append
                  ) ;string-contains?
      ) ;check-true
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 2. plan → autoplan：pending 为 'to-auto 时状态栏显示 “plan → autoplan” 过渡
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-status2)
  (%pi-app-plan-mode-pending-set! app 'to-auto)
  (%pi-app-apply-plan-mode-transition! app)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "plan → autoplan")))
      (check-true (string? line))
      (check-false (string-contains? line (string-append %fg-dim "📝 plan → autoplan"))
      ) ;check-false
      (check-true (string-contains? line
                    (string-append %fg-dim
                      " · /plan --auto: plan and run without questions or approval · /plan --quit: exit plan mode"
                      %ansi-reset
                    ) ;string-append
                  ) ;string-contains?
      ) ;check-true
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 3. pending 为 #f 时保持稳定文案（无过渡箭头）
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-status)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-true (string? (find-line frame "📝 autoplan")))
    (check-false (find-line frame "→"))
  ) ;let-values
) ;let*

(check-report)

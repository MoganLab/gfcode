;; pi-app-frame-lines 自动审查状态栏配色
;; 自动审查 review-mode 状态栏保留模式名称原色，仅弱化首个 “ · ” 起的
;; 轮次后缀，对齐规划态与下方上下文信息的 dim 配色；末尾复位，其他扩展
;; 状态栏不受影响。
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

;; 在帧中定位审查状态栏行（按纯文本匹配，去 ANSI 后比较）

(define (find-line frame plain-needle)
  (find (lambda (l) (string-contains? (strip-ansi l) plain-needle)) frame)
) ;define

;; 1. review --auto 状态栏：模式名称原色，首个 “ · ” 起的轮次后缀 dim，末尾复位
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "review-mode" "🔍 review --auto · round 1")
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review --auto")))
      (check-true (string? line))
      ;; 纯文本完整保留轮次内容
      (check (strip-ansi line) => "🔍 review --auto · round 1")
      ;; 模式名称（首个 “ · ” 前）不在 dim 区段内：其前无 %fg-dim
      (check-false (string-contains? line (string-append %fg-dim "🔍 review --auto")))
      ;; 轮次后缀以 dim 着色并包含首个分隔符及其后全部文本
      (check-true (string-contains? line
                    (string-append %fg-dim " · round 1" %ansi-reset)
                  ) ;string-contains?
      ) ;check-true
      ;; 末尾以复位收尾，避免后续 footer 行被串染
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 2. 轮次递增后缀同样弱化
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "review-mode" "🔍 review --auto · round 3")
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review --auto")))
      (check-true (string? line))
      (check (strip-ansi line) => "🔍 review --auto · round 3")
      (check-false (string-contains? line (string-append %fg-dim "🔍 review --auto")))
      (check-true (string-contains? line
                    (string-append %fg-dim " · round 3" %ansi-reset)
                  ) ;string-contains?
      ) ;check-true
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 3. 手动审查状态栏无后缀，不应用 dim 配色
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "review-mode" "🔍 review")
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "🔍 review")))
      (check-true (string? line))
      (check (strip-ansi line) => "🔍 review")
      (check-false (string-contains? line %fg-dim))
    ) ;let
  ) ;let-values
) ;let*

;; 4. 移除 review-mode（传 #f）后状态栏消失，不再渲染残留配色
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "review-mode" "🔍 review --auto · round 1")
  (handle-extension-ui! app 'status "review-mode" #f)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-false (find-line frame "review --auto"))
  ) ;let-values
) ;let*

;; 5. review-mode 配色不影响 plan-mode 状态栏，两者并存各自渲染
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "review-mode" "🔍 review --auto · round 2")
  (handle-extension-ui! app 'status "plan-mode"
    "📝 plan --auto · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
  ) ;handle-extension-ui!
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((review-line (find-line frame "🔍 review --auto"))
          (plan-line (find-line frame "📝 plan --auto")))
      (check-true (string? review-line))
      (check-true (string? plan-line))
      (check-true (string-contains? review-line
                    (string-append %fg-dim " · round 2" %ansi-reset)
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

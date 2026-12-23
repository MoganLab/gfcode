;; pi-app-frame-lines 规划态状态栏配色与宽度裁剪
;; 规划态 plan-mode 状态栏保留模式名称原色，仅弱化首个 “ · ” 起的操作提示，
;; 对齐下方上下文信息的 dim 配色；末尾复位，其他扩展状态栏不受影响。
;; 终端宽度容不下整行时隐藏末尾退出提示（“ · /plan --quit: exit plan mode”），
;; 保留模式名称与切换提示，随宽度动态裁剪与恢复。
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

;; 常量对齐实现：模式名称原色，操作提示 dim，末尾复位

(define %plan-status
  "📝 plan --auto · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
) ;define

(define %plan-status2
  "📝 plan · /plan --auto: plan and run without questions or approval · /plan --quit: exit plan mode"
) ;define

;; 在帧中定位规划态状态栏行（按纯文本匹配，去 ANSI 后比较）

(define (find-line frame plain-needle)
  (find (lambda (l) (string-contains? (strip-ansi l) plain-needle)) frame)
) ;define

;; 1. plan --auto 状态栏：模式名称原色，首个 “ · ” 起的操作提示 dim，末尾复位
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-status)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "📝 plan --auto")))
      (check-true (string? line))
      ;; 纯文本完整保留提示内容
      (check (strip-ansi line) => %plan-status)
      ;; 模式名称（首个 “ · ” 前）不在 dim 区段内：其前无 %fg-dim
      (check-false (string-contains? line (string-append %fg-dim "📝 plan --auto")))
      ;; 操作提示以 dim 着色并包含首个分隔符及其后全部文本
      (check-true (string-contains? line
                    (string-append %fg-dim
                      " · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
                      %ansi-reset
                    ) ;string-append
                  ) ;string-contains?
      ) ;check-true
      ;; 末尾以复位收尾，避免后续 footer 行被串染
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 2. plan 模式状态栏：同样弱化 “ · ” 起的操作提示
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-status2)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "📝 plan")))
      (check-true (string? line))
      (check (strip-ansi line) => %plan-status2)
      (check-false (string-contains? line (string-append %fg-dim "📝 plan")))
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

;; 3. 其他扩展状态栏不受 plan-mode 配色影响：纯文本原样渲染
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
       (other-status "☁ extension ready")
      ) ;
  (handle-extension-ui! app 'status "other-extension" other-status)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "extension ready")))
      (check-true (string? line))
      (check (strip-ansi line) => other-status)
      (check-false (string-contains? line %fg-dim))
    ) ;let
  ) ;let-values
) ;let*

;; 4. 移除 plan-mode（传 #f）后状态栏消失，不再渲染残留配色
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-status)
  (handle-extension-ui! app 'status "plan-mode" #f)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-false (find-line frame "plan --auto"))
  ) ;let-values
) ;let*

;; plan-mode 状态栏退出提示随宽度动态裁剪：宽度恰好容下全文时完整显示；
;; 少一列即隐藏末尾退出提示（“ · /plan --quit: exit plan mode”），保留模式
;; 名称与切换提示，末尾复位符补回。两种模式各自验证宽度边界与动态缩放。

(define %plan-auto-full
  "📝 plan --auto · /plan: switch to plan mode (Q&A + approval) · /plan --quit: exit plan mode"
) ;define

(define %plan-auto-narrow
  "📝 plan --auto · /plan: switch to plan mode (Q&A + approval)"
) ;define

;; 5. plan --auto 宽屏：完整提示
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-auto-full)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "📝 plan --auto")))
      (check (strip-ansi line) => %plan-auto-full)
      (check-true (string-contains? (strip-ansi line) "/plan --quit"))
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 6. plan --auto 窄屏（宽度 = 全文宽 - 1）：隐藏退出提示
(let* ((vterm (make-virtual-terminal :width 90 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-auto-full)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "📝 plan --auto")))
      (check (strip-ansi line) => %plan-auto-narrow)
      (check-false (string-contains? (strip-ansi line) "/plan --quit"))
      (check-true (string-contains? (strip-ansi line) "/plan: switch to plan mode"))
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 7. plan 模式同样在窄屏隐藏退出提示（宽度 = 全文宽 - 1）
(let* ((vterm (make-virtual-terminal :width 96 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-status2)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "📝 plan")))
      (check (strip-ansi line)
        =>
        "📝 plan · /plan --auto: plan and run without questions or approval"
      ) ;check
      (check-false (string-contains? (strip-ansi line) "/plan --quit"))
      (check-true (string-contains? (strip-ansi line) "/plan --auto: plan and run"))
      (check-true (string-ends? line %ansi-reset))
    ) ;let
  ) ;let-values
) ;let*

;; 8. 动态缩放：plan --auto 由宽变窄隐藏退出提示，再变宽恢复
(let* ((vterm (make-virtual-terminal :width 120 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'status "plan-mode" %plan-auto-full)
  ;; 宽屏：完整
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "📝 plan --auto")))
      (check (strip-ansi line) => %plan-auto-full)
    ) ;let
  ) ;let-values
  ;; 缩窄到 90：隐藏退出提示
  (virtual-terminal-resize! vterm 90 24)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "📝 plan --auto")))
      (check (strip-ansi line) => %plan-auto-narrow)
      (check-false (string-contains? (strip-ansi line) "/plan --quit"))
    ) ;let
  ) ;let-values
  ;; 再拉宽到 120：恢复完整
  (virtual-terminal-resize! vterm 120 24)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (let ((line (find-line frame "📝 plan --auto")))
      (check (strip-ansi line) => %plan-auto-full)
      (check-true (string-contains? (strip-ansi line) "/plan --quit"))
    ) ;let
  ) ;let-values
) ;let*

(check-report)

;; pi-app-frame-lines 全屏预览隐藏与恢复 Widget
;; plan.md 全屏预览隐藏应用页脚、扩展 Status 与所有位置 Widget（above/below/legacy），
;; 回收的空间让预览正文顶到屏幕底部；切回半屏或退出后恢复。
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
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive render)
) ;import
(check-set-mode! 'report-failed)

(define (contains? frame text)
  (any (lambda (l) (string-contains? (strip-ansi l) text)) frame)
) ;define

(define (lines-count<= frame n)
  (<= (length frame) n)
) ;define

;; 全屏预览隐藏所有位置 Widget 与 Status，退出后恢复
(let* ((vterm (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vterm))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  ;; 先挂上三种位置的 Widget 与 plan-mode Status
  (handle-extension-ui! app
    'status
    "plan-mode"
    "📝 plan --auto · /plan --quit: exit"
  ) ;handle-extension-ui!
  (handle-extension-ui! app 'widget "legacy" '("LEGACY"))
  (handle-extension-ui! app 'widget "top" '("TOP-W") '((placement . aboveEditor)))
  (handle-extension-ui! app 'widget "bot" '("BOT-W") '((placement . belowEditor)))
  (handle-extension-ui! app 'preview "plan.md" lines)
  (let-values (((frame _) (pi-app-frame-lines app)))
    ;; 全屏：帧不超终端高度
    (check-true (lines-count<= frame 30))
    ;; 全部 Widget 与 Status 被隐藏
    (check-false (contains? frame "TOP-W"))
    (check-false (contains? frame "BOT-W"))
    (check-false (contains? frame "LEGACY"))
    (check-false (contains? frame "plan --auto"))
    ;; 预览正文仍在
    (check-true (contains? frame "Line 1 of the plan"))
  ) ;let-values
  ;; Tab 切到半屏：状态栏与 Widget 恢复
  (component-handle-input (pi-app-active-selector app) 'tab)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-true (contains? frame "TOP-W"))
    (check-true (contains? frame "BOT-W"))
    (check-true (contains? frame "LEGACY"))
    (check-true (contains? frame "plan --auto"))
  ) ;let-values
  ;; 再 Tab 切回全屏：再次隐藏
  (component-handle-input (pi-app-active-selector app) 'tab)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-false (contains? frame "TOP-W"))
    (check-false (contains? frame "BOT-W"))
  ) ;let-values
  ;; Enter 退出预览：恢复
  (component-handle-input (pi-app-active-selector app) 'enter)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-true (contains? frame "TOP-W"))
    (check-true (contains? frame "BOT-W"))
  ) ;let-values
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

(check-report)

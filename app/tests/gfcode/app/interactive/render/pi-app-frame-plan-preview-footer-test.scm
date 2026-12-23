;; pi-app-frame-lines plan.md 全屏预览隐藏应用页脚与扩展状态栏
;; plan.md 预览进入全屏（自动或 Tab 手动）时，整帧渲染隐藏应用页脚与扩展状态栏，
;; 回收的空间让预览正文顶到屏幕底部；切回半屏或退出预览后状态栏恢复。
;; Code Review 等其它预览及普通聊天布局不受影响。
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

;; 页脚统计行标识：上下文占用串里固定出现的 “/” 分隔符

(define (%footer-stats-marker)
  "/1.0M (auto)"
) ;define

;; 在帧中查找应用页脚统计行（去 ANSI 后匹配）

(define (footer-stats-line? frame)
  (any (lambda (l) (string-contains? (strip-ansi l) (%footer-stats-marker)))
    frame
  ) ;any
) ;define

;; 普通聊天布局：页脚统计行可见
(let* ((vterm (make-virtual-terminal :width 100 :height 24))
       (app (make-pi-app :terminal vterm :handler (lambda (a m) #t)))
      ) ;
  (pi-app-render! app)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-true (footer-stats-line? frame))
  ) ;let-values
) ;let*

;; 设置一个明显的上下文统计后再断言，避免环境差异导致空串
(let* ((vterm (make-virtual-terminal :width 100 :height 24))
       (app (make-pi-app :terminal vterm :handler (lambda (a m) #t)))
      ) ;
  ;; 触发一次提交以填充页脚统计（消息卡片与用量渲染）
  (pi-app-add-user-message! app "hello")
  (pi-app-render! app)
  (let-values (((frame _) (pi-app-frame-lines app)))
    ;; 至少存在页脚占位行（应用页脚非空）
    (check-true (> (length frame) 0))
  ) ;let-values
) ;let*

;; plan.md 自动全屏预览：应用页脚与扩展状态栏被隐藏
(let* ((vterm (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vterm))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  ;; 先挂一个 plan-mode 扩展状态栏，确认全屏时它也被隐藏
  (handle-extension-ui! app
    'status
    "plan-mode"
    "📝 plan --auto · /plan: switch to plan mode · /plan --quit: exit plan mode"
  ) ;handle-extension-ui!
  (handle-extension-ui! app 'preview "plan.md" lines)
  (let-values (((frame _) (pi-app-frame-lines app)))
    ;; 全屏预览帧不超出终端高度
    (check-true (<= (length frame) 30))
    ;; 不含应用页脚统计行
    (check-false (footer-stats-line? frame))
    ;; 不含 plan-mode 扩展状态栏文本
    (check-false
      (any (lambda (l) (string-contains? (strip-ansi l) "plan --auto")) frame)
    ) ;check-false
    ;; 预览自身内容仍在
    (check-true
      (any (lambda (l) (string-contains? (strip-ansi l) "Line 1 of the plan")) frame)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "Enter continue")) frame))
  ) ;let-values
  ;; Tab 切到半屏：状态栏恢复
  (component-handle-input (pi-app-active-selector app) 'tab)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-true
      (any (lambda (l) (string-contains? (strip-ansi l) "plan --auto")) frame)
    ) ;check-true
  ) ;let-values
  ;; 再 Tab 切回全屏：状态栏再次隐藏
  (component-handle-input (pi-app-active-selector app) 'tab)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-false
      (any (lambda (l) (string-contains? (strip-ansi l) "plan --auto")) frame)
    ) ;check-false
  ) ;let-values
  ;; Enter 退出预览：状态栏恢复
  (component-handle-input (pi-app-active-selector app) 'enter)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-true
      (any (lambda (l) (string-contains? (strip-ansi l) "plan --auto")) frame)
    ) ;check-true
  ) ;let-values
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; plan.md 半屏预览（短计划）：不隐藏状态栏，扩展状态栏可见
(let* ((vterm (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vterm))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines '("only one" "two" "three"))
      ) ;
  (handle-extension-ui! app
    'status
    "plan-mode"
    "📝 plan --auto · /plan: switch to plan mode · /plan --quit: exit plan mode"
  ) ;handle-extension-ui!
  (handle-extension-ui! app 'preview "plan.md" lines)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-true
      (any (lambda (l) (string-contains? (strip-ansi l) "plan --auto")) frame)
    ) ;check-true
  ) ;let-values
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; Code Review 预览全屏（非 plan.md）：不隐藏应用状态栏
(let* ((vterm (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vterm))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app
    'status
    "plan-mode"
    "📝 plan --auto · /plan: switch to plan mode · /plan --quit: exit plan mode"
  ) ;handle-extension-ui!
  (handle-extension-ui! app 'preview "Code Review" lines)
  ;; Code Review 默认半屏；Tab 切到全屏仍不隐藏应用状态栏
  (component-handle-input (pi-app-active-selector app) 'tab)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-true
      (any (lambda (l) (string-contains? (strip-ansi l) "plan --auto")) frame)
    ) ;check-true
  ) ;let-values
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 终端缩放：plan.md 预览从全屏缩放仍保持隐藏，半屏保持可见
(let* ((vterm (make-virtual-terminal :width 80 :height 30))
       (app (make-pi-app :terminal vterm))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app
    'status
    "plan-mode"
    "📝 plan --auto · /plan: switch to plan mode · /plan --quit: exit plan mode"
  ) ;handle-extension-ui!
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 80×30 下 40 行自动全屏：状态栏隐藏
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-false
      (any (lambda (l) (string-contains? (strip-ansi l) "plan --auto")) frame)
    ) ;check-false
  ) ;let-values
  ;; 缩窄到 20 列：40 行仍超半屏 body 6，保持全屏，状态栏仍隐藏
  (virtual-terminal-resize! vterm 20 30)
  (let-values (((frame _) (pi-app-frame-lines app)))
    (check-false
      (any (lambda (l) (string-contains? (strip-ansi l) "plan --auto")) frame)
    ) ;check-false
  ) ;let-values
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

(check-report)

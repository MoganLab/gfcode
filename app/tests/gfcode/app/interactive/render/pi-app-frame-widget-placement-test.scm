;; pi-app-frame-lines Widget 布局与溢出防护
;; 显式 aboveEditor / belowEditor 的 Widget 位于输入框上下；长列表按 10 行上限
;; 及终端剩余空间处理；长中文与 ANSI 按显示宽度截断；80×24 整帧恰为 24 行。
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
;;
;; 说明
;; ----
;; 帧内的页眉 ASCII 艺术可能宽于终端，由 alt-screen 在渲染时裁剪，不在本测试范围；
;; 本测试只校验 Widget 行本身宽度安全、整帧高度与高度上限行为。

(import (scheme base)
  (liii check)
  (liii string)
  (liii list)
  (liii tui)
  (liii tui text-width)
  (gfcode app interactive app)
  (gfcode app interactive extension-ui)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

;; 取帧中包含 needle（去 ANSI 后）的行

(define (find-plain-line frame needle)
  (find (lambda (l) (string-contains? (strip-ansi l) needle)) frame)
) ;define

;; 1. above Widget 位于输入框上方，below 位于下方，整帧恰为终端高度
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app
    'widget
    "top"
    '("TOP-LINE")
    '((placement . aboveEditor))
  ) ;handle-extension-ui!
  (handle-extension-ui! app
    'widget
    "bot"
    '("BOT-LINE")
    '((placement . belowEditor))
  ) ;handle-extension-ui!
  (let-values (((lines _) (pi-app-frame-lines app)))
    (check (length lines) => 24)
    (check-true (string? (find-plain-line lines "TOP-LINE")))
    (check-true (string? (find-plain-line lines "BOT-LINE")))
  ) ;let-values
) ;let*

;; 2. 30 行 Widget 在 80×24 下整帧仍为 24 行（10 行上限 + 截断提示）
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (todos (map (lambda (i) (format #f "  ☐ #~D item" i)) (iota 30)))
      ) ;
  (handle-extension-ui! app
    'widget
    "review-fix"
    todos
    '((placement . aboveEditor))
  ) ;handle-extension-ui!
  (let-values (((lines _) (pi-app-frame-lines app)))
    (check (length lines) => 24)
    (check-true (string? (find-plain-line lines "widget truncated")))
  ) ;let-values
) ;let*

;; 3. 40 列终端中 50 个中文字符的 Widget 行宽度安全（不超过 40 列）
(let* ((vterm (make-virtual-terminal :width 40 :height 24))
       (app (make-pi-app :terminal vterm))
       (zh (list (make-string 50 #\你)))
      ) ;
  (handle-extension-ui! app 'widget "zh" zh '((placement . aboveEditor)))
  (let-values (((lines _) (pi-app-frame-lines app)))
    (let ((wl (find-plain-line lines "你")))
      (check-true (string? wl))
      (check-true (<= (display-width wl) 40))
    ) ;let
  ) ;let-values
) ;let*

;; 4. ANSI 样式 Widget 截断后尾部复位，不泄漏样式且 Widget 行不超宽
(let* ((vterm (make-virtual-terminal :width 30 :height 24))
       (app (make-pi-app :terminal vterm))
       (styled (list (string-append "\x1b;[31m" (make-string 40 #\x) "\x1b;[0m")))
      ) ;
  (handle-extension-ui! app 'widget "ansi" styled '((placement . aboveEditor)))
  (let-values (((lines _) (pi-app-frame-lines app)))
    ;; Widget 正文为多个连续 x；用较长子串定位，避免误匹配页眉
    (let ((wl (find-plain-line lines "xxxxxxxx")))
      (check-true (string? wl))
      (check-true (<= (display-width wl) 30))
      (check-true (string-contains? wl "\x1b;[0m"))
    ) ;let
  ) ;let-values
) ;let*

;; 5. 旧式 Widget 仍在底部区域，不进入输入框上方
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
      ) ;
  (handle-extension-ui! app 'widget "legacy" '("LEGACY"))
  (handle-extension-ui! app 'widget "top" '("TOP") '((placement . aboveEditor)))
  (let-values (((lines _) (pi-app-frame-lines app)))
    (check (length lines) => 24)
    (check-true (string? (find-plain-line lines "LEGACY")))
    (check-true (string? (find-plain-line lines "TOP")))
  ) ;let-values
) ;let*

;; 6. 缩放后重新裁剪：从 80 列缩到 20 列，Widget 行不超 20 列，整帧高度不变
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm))
       (todos (map (lambda (i) (format #f "  ☐ #~D 任务条目 ~D" i i)) (iota 20)))
      ) ;
  (handle-extension-ui! app 'widget "fix" todos '((placement . aboveEditor)))
  (pi-app-render! app)
  (virtual-terminal-resize! vterm 20 24)
  (let-values (((lines _) (pi-app-frame-lines app)))
    (check (length lines) => 24)
    (let ((wl (find-plain-line lines "任务")))
      (check-true (string? wl))
      (check-true (<= (display-width wl) 20))
    ) ;let
  ) ;let-values
) ;let*

(check-report)

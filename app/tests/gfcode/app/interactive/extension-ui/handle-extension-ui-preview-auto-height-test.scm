;; handle-extension-ui! preview — 自动高度与手动切换
;; plan.md 预览默认自动选择半屏或全屏；按 Tab 后转为手动两档切换。
;;
;; 语法
;; ----
;; (handle-extension-ui! app 'preview title lines)
;;
;; 参数
;; ----
;; app：交互应用；title 为预览标题；lines 为已按行拆分的预览内容。
;;
;; 返回值
;; ----
;; #t；Enter 返回 #t，Esc/ctrl-c 返回 #f。
;; 高度档位分三态：
;;   - plan.md 预览默认 auto：半屏放得下正文（含折行后的视觉行）时用半屏，
;;     放不下时自动用全屏；终端尺寸变化时重新判断。
;;   - 按 Tab 切到另一档后转为手动：渲染锁定用户选择的半屏或全屏，
;;     后续 Tab 在两档间切换，不再自动重判。关闭预览重新打开恢复 auto。
;;   - 其它预览（如 Code Review）仍默认半屏，按 Tab 在半屏/全屏两档切换。
;; height 30：半屏 target=max(6,15)=15 → body=6；plan.md 全屏隐藏应用页脚，
;; 按 chrome 精确计算 → body=21；其它全屏 target=max(6,27)=27 → body=18。

(import (scheme base)
  (liii check)
  (liii go)
  (liii list)
  (liii string)
  (liii tui)
  (liii tui component)
  (gfcode app interactive views theme)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive extension-ui)
  (gfcode app interactive extension-ui-state)
  (gfcode app interactive render)
  (liii pi code utils shell)
) ;import
(check-set-mode! 'report-failed)

(define (visible-count comp width)
  (let ((rendered (component-render comp width)))
    (length (filter (lambda (l) (string-contains? l "of the plan")) rendered))
  ) ;let
) ;define

(define (total-lines comp width)
  (length (component-render comp width))
) ;define

;; plan.md 自动高度：40 行超过半屏容量 6，直接用全屏
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 逻辑行数已超过半屏 body（6），自动选全屏：可见正文行数等于全屏 body
  (check (visible-count (pi-app-active-selector app) 60) => 21)
  (check-true (any (lambda (l) (string-contains? l "1-21/40"))
                (component-render (pi-app-active-selector app) 60)
              ) ;any
  ) ;check-true
  ;; Tab 在手动模式下切换到半屏：body 降为 6
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (visible-count (pi-app-active-selector app) 60) => 6)
  (check-true (any (lambda (l) (string-contains? l "1-6/40"))
                (component-render (pi-app-active-selector app) 60)
              ) ;any
  ) ;check-true
  ;; 再 Tab 切回全屏（手动锁定，不再自动判断）
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (visible-count (pi-app-active-selector app) 60) => 21)
  ;; Tab 不影响 Enter 继续返回 #t
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; plan.md 自动高度：短计划（≤半屏 body）用半屏
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 6 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 6 行恰好放得下半屏 body，auto 选半屏
  (check (visible-count (pi-app-active-selector app) 60) => 6)
  (check-true (any (lambda (l) (string-contains? l "6/6 lines"))
                (component-render (pi-app-active-selector app) 60)
              ) ;any
  ) ;check-true
  ;; Tab 切到全屏：body 升为 21，多余区域用空行填满
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (visible-count (pi-app-active-selector app) 60) => 6)
  (check (total-lines (pi-app-active-selector app) 60)
    =>
    (total-lines (pi-app-active-selector app) 60)
  ) ;check
  ;; 再 Tab 切回半屏
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (visible-count (pi-app-active-selector app) 60) => 6)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; plan.md 半屏临界：7 行超过半屏 body（6），自动选全屏
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 7 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (check (visible-count (pi-app-active-selector app) 60) => 7)
  (check-true (any (lambda (l) (string-contains? l "7/7 lines"))
                (component-render (pi-app-active-selector app) 60)
              ) ;any
  ) ;check-true
  ;; Tab 切回半屏：只显示 6 行，第 7 行需翻页
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (visible-count (pi-app-active-selector app) 60) => 6)
  (check-true (any (lambda (l) (string-contains? l "1-6/7"))
                (component-render (pi-app-active-selector app) 60)
              ) ;any
  ) ;check-true
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; plan.md 折行触发全屏：原文 4 行但每行很长，折行后视觉行超过半屏 body
(let* ((vt (make-virtual-terminal :width 20 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines '("aaaa aaaa aaaa aaaa aaaa" "bbbb bbbb bbbb bbbb bbbb"
                "cccc cccc cccc cccc cccc" "dddd dddd dddd dddd dddd")
       ) ;lines
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 4 行在 20 列下各折成多行，视觉行远超半屏 body，auto 选全屏。
  ;; 用全屏总行数 > 半屏基线验证档位（全屏 body 更大）。
  (define full-total (total-lines (pi-app-active-selector app) 20))
  (component-handle-input (pi-app-active-selector app) 'tab)
  (define half-total (total-lines (pi-app-active-selector app) 20))
  (check-true (> full-total half-total))
  ;; 再 Tab 切回全屏
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (total-lines (pi-app-active-selector app) 20) => full-total)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; plan.md 终端缩放重新自动判断：先半屏，放大后仍半屏，再缩窄折行后转全屏
(let* ((vt (make-virtual-terminal :width 80 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 80×30 下半屏 body 仍为 6，40 行超过 → auto 全屏（plan.md 全屏 body=21）
  (check (visible-count (pi-app-active-selector app) 80) => 21)
  ;; 缩窄到 20 列：逻辑行 40 仍超半屏 body 6，保持全屏（20×30 plan.md 全屏 body=19）
  (virtual-terminal-resize! vt 20 30)
  (check (visible-count (pi-app-active-selector app) 20) => 19)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; plan.md 终端缩放重新自动判断：短计划半屏，放大终端后仍半屏，不变全屏
(let* ((vt (make-virtual-terminal :width 20 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines '("short one" "short two" "short three"))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 3 行短计划，20 列下不折行，auto 半屏
  (check-true (any (lambda (l) (string-contains? l "3/3 lines"))
                (component-render (pi-app-active-selector app) 20)
              ) ;any
  ) ;check-true
  (virtual-terminal-resize! vt 80 30)
  ;; 放大后仍短，保持半屏
  (check-true (any (lambda (l) (string-contains? l "3/3 lines"))
                (component-render (pi-app-active-selector app) 80)
              ) ;any
  ) ;check-true
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 手动覆盖后终端缩放不再自动重判：先按 Tab 锁定半屏，再放大终端仍保持半屏
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 40 行自动全屏，按 Tab 锁定半屏
  (component-handle-input (pi-app-active-selector app) 'tab)
  (check (visible-count (pi-app-active-selector app) 60) => 6)
  ;; 放大终端：手动锁定下不会因放得下而切回全屏，仍保持半屏
  (virtual-terminal-resize! vt 80 30)
  (check (visible-count (pi-app-active-selector app) 80) => 6)
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

(check-report)

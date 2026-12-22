;; handle-extension-ui! preview — 滚动边界与空格翻页
;; 滚动按视觉行计量，到底停在最末整屏，不再产生底部空白；空格与 PgDn 等价。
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
;; j/k 与 ↑↓、Space/PgDn 与 page-down 等价；滚动上限为 (- 视觉行总数 body)，
;; 滚到底后再按键画面不动，body 区域始终被正文填满，不补空行。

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

;; 滚到底停在最末整屏：半屏 body=6，40 行逻辑行不折行 → 40 视觉行，max-off=34
;; 连续 down 越过末页后画面不动，最后一屏恒为 35-40 行，indicator 显示合计。
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 40 行自动全屏，手动 Tab 切到半屏以验证 body=6 的滚动边界
  (component-handle-input (pi-app-active-selector app) 'tab)
  (define comp (pi-app-active-selector app))
  (check (visible-count comp 60) => 6)
  (define base-total (total-lines comp 60))
  ;; down 34 次恰好到末页（offset 34，可见 35-40 行）
  (let loop
    ((n 34))
    (when (> n 0)
      (component-handle-input comp 'down)
      (loop (- n 1))
    ) ;when
  ) ;let
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 40 of the plan")) rendered)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "40/40 lines")) rendered))
  ) ;let
  ;; 继续按 j 不再前进：末行仍在，且不出现新的空行（总行数恒定）
  (component-handle-input comp "j")
  (component-handle-input comp "j")
  (component-handle-input comp 'down)
  (check (total-lines comp 60) => base-total)
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 40 of the plan")) rendered)
    ) ;check-true
    ;; 末屏首行 Line 35 仍在窗口顶部，未被空行挤掉
    (check-true (any (lambda (l) (string-contains? l "Line 35 of the plan")) rendered)
    ) ;check-true
  ) ;let
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 短内容不可滚动：正文不超过一屏时 down/j/Space/PgDn 都无效，停在首屏
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines '("only one" "two" "three"))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (define comp (pi-app-active-selector app))
  (define base-total (total-lines comp 60))
  (check-true (any (lambda (l) (string-contains? l "3/3 lines")) (component-render comp 60))
  ) ;check-true
  (component-handle-input comp 'down)
  (component-handle-input comp "j")
  (component-handle-input comp 'page-down)
  (component-handle-input comp 'space)
  (check (total-lines comp 60) => base-total)
  ;; 仍在首屏，首行可见
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "only one")) rendered))
  ) ;let
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 空格与 PgDn 等价：每次向下翻一整屏，最后一屏不足一页时停在最末整屏
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 40 行自动全屏，plan.md 全屏 body=21，max-off=19
  (define comp (pi-app-active-selector app))
  (check (visible-count comp 60) => 21)
  ;; 空格翻一页：offset 0 → 19（clamp 到末页），可见 20-40 行
  (component-handle-input comp 'space)
  (let ((rendered (component-render comp 60)))
    (check-false (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-false
    (check-true (any (lambda (l) (string-contains? l "Line 20 of the plan")) rendered)
    ) ;check-true
  ) ;let
  ;; 已到末页：末行 Line 40 可见
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 40 of the plan")) rendered)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "40/40 lines")) rendered))
  ) ;let
  ;; 再空格不动
  (define base-total (total-lines comp 60))
  (component-handle-input comp 'space)
  (check (total-lines comp 60) => base-total)
  ;; PgUp 回退一页与空格对称：回到首页，首行可见
  (component-handle-input comp 'page-up)
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-true
  ) ;let
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 空格按字符串到达：终端把空格字符传成 " " 字符串时仍触发翻页
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (define comp (pi-app-active-selector app))
  (component-handle-input comp " ")
  (let ((rendered (component-render comp 60)))
    ;; 空格翻到末页（body=21，max-off=19）：首行滚出，末行可见
    (check-false (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-false
    (check-true (any (lambda (l) (string-contains? l "Line 40 of the plan")) rendered)
    ) ;check-true
  ) ;let
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 折行后滚动按视觉行：窄终端下长行折成多行，空格翻页逐视觉行推进
(let* ((vt (make-virtual-terminal :width 20 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines '("aaaa aaaa aaaa aaaa aaaa" "bbbb bbbb bbbb bbbb bbbb"
                "cccc cccc cccc cccc cccc" "dddd dddd dddd dddd dddd")
       ) ;lines
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  ;; 4 行在 20 列下折成约 24 视觉行，超过半屏 body 6 → 自动全屏（20×30 body=19）
  (define comp (pi-app-active-selector app))
  (define base-total (total-lines comp 20))
  ;; 空格翻页到底再按 j：总行数恒定，末行 dddd 可见
  (let loop
    ((n 5))
    (when (> n 0)
      (component-handle-input comp 'space)
      (loop (- n 1))
    ) ;when
  ) ;let
  (component-handle-input comp "j")
  (component-handle-input comp "j")
  (check (total-lines comp 20) => base-total)
  (let ((rendered (component-render comp 20)))
    (check-true (any (lambda (l) (string-contains? l "dddd")) rendered))
  ) ;let
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

;; 切换半屏/全屏后滚动边界重新 clamp：到底后 Tab 切档，末行仍在且无空白
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (extension-ui-state-answers (%pi-app-extension-ui app)))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (define comp (pi-app-active-selector app))
  ;; 全屏滚到底（plan.md 全屏 body=21，max-off=19）
  (let loop
    ((n 5))
    (when (> n 0)
      (component-handle-input comp 'space)
      (loop (- n 1))
    ) ;when
  ) ;let
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 40 of the plan")) rendered)
    ) ;check-true
  ) ;let
  (define full-total (total-lines comp 60))
  ;; 切到半屏：offset 19 仍有效（半屏 max-off=34），可见 20-25 行，无空白
  (component-handle-input comp 'tab)
  (check (visible-count comp 60) => 6)
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 20 of the plan")) rendered)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "20-25/40")) rendered))
  ) ;let
  ;; 半屏全屏 chrome 行数相同，总行数差等于正文差（21-6=15）
  (check (total-lines comp 60) => (- full-total 15))
  ;; 半屏再 Space 翻到末页，末行可见且不补空白
  (component-handle-input comp 'space)
  (component-handle-input comp 'space)
  (component-handle-input comp 'space)
  (let ((rendered (component-render comp 60)))
    (check-true (any (lambda (l) (string-contains? l "Line 40 of the plan")) rendered)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "40/40 lines")) rendered))
  ) ;let
  (component-handle-input comp "j")
  (check (total-lines comp 60) => (- full-total 15))
  (component-handle-input comp 'enter)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

(check-report)

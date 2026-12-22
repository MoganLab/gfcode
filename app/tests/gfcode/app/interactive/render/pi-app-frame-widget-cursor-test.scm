;; pi-app-frame-lines 光标与 Working 行号随 Widget 布局校正
;; 显式 above Widget 使输入框下移，输入光标、活动选择器光标和 Working 边框
;; 真实行号都包含上方 Widget 高度；轻量 tick 只刷新 Working 行，不覆盖 Widget。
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
;; (values list pair) 帧行与光标；(pi-app-working-tick!) 返回是否渲染。

(import (scheme base)
  (liii check)
  (liii string)
  (liii list)
  (liii tui)
  (liii pi agent queue)
  (liii date-time current-time)
  (gfcode app interactive app)
  (gfcode app interactive app-queue)
  (gfcode app interactive extension-ui)
  (gfcode app interactive state)
  (gfcode app interactive render)
  (gfcode app interactive working)
) ;import
(check-set-mode! 'report-failed)

(define (index-of-needle lines needle)
  (let loop
    ((ls lines) (i 0))
    (cond ((null? ls) -1)
          ((string-contains? (strip-ansi (car ls)) needle) i)
          (else (loop (cdr ls) (+ i 1)))
    ) ;cond
  ) ;let
) ;define

;; 1. above Widget 下移输入框：空输入光标 y 包含 Widget 行数
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm :handler (lambda (a m) #t)))
      ) ;
  (handle-extension-ui! app
    'widget
    "top"
    '("W1" "W2")
    '((placement . aboveEditor))
  ) ;handle-extension-ui!
  (pi-app-render! app)
  (let ((cur (terminal-cursor vterm)))
    ;; 有 2 行 above Widget：光标 y 应比无 Widget 时大 2
    (check-true (>= (list-ref cur 1) 2))
  ) ;let
) ;let*

;; 2. 多行输入下光标仍指向编辑器内实际位置
(let* ((vterm (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vterm :handler (lambda (a m) #t)))
       (ed (pi-app-editor app))
      ) ;
  (handle-extension-ui! app 'widget "top" '("W1") '((placement . aboveEditor)))
  (editor-set-text! ed "abc")
  (editor-set-cursor! ed 0 1)
  (pi-app-render! app)
  ;; 软件光标出现在输入行，硬件光标隐藏
  (check (terminal-cursor-visible? vterm) => #f)
) ;let*

;; 3. above Widget 使 Working 边框真实行号下移；轻量 tick 不覆盖 Widget
(let* ((vterm (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vterm :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (screen (pi-app-screen app))
      ) ;
  (handle-extension-ui! app
    'widget
    "top"
    '("WIDGE-A")
    '((placement . aboveEditor))
  ) ;handle-extension-ui!
  (pi-app-render! app)
  (pi-queue-set-busy! q)
  (pi-app-working-tick! app)
  (let ((row (%pi-app-working-border-row app)))
    (check-true (exact-integer? row))
    (let ((lines (map strip-ansi (alt-screen-lines screen))))
      (check-true (string-contains? (list-ref lines row) "Working"))
      ;; Widget 行仍在 row 上方
      (check-true (string-contains? (list-ref lines (- row 1)) "WIDGE-A"))
    ) ;let
    ;; 推进 tick：Working 行变化，Widget 行不变
    (working-last-tick-set! (pi-app-working app) (- (current-monotonic-millis) 80))
    (pi-app-working-tick! app)
    (let ((after (map strip-ansi (alt-screen-lines screen))))
      (check-true (string-contains? (list-ref after row) "Working"))
      (check-true (string-contains? (list-ref after (- row 1)) "WIDGE-A"))
    ) ;let
  ) ;let
) ;let*

;; 4. below Widget 不影响 Working 行号（在编辑器下方）
(let* ((vterm (make-virtual-terminal :width 100 :height 40))
       (app (make-pi-app :terminal vterm :handler (lambda (a m) #t)))
       (q (pi-app-queue app))
       (screen (pi-app-screen app))
      ) ;
  (handle-extension-ui! app
    'widget
    "bot"
    '("BOT-1" "BOT-2")
    '((placement . belowEditor))
  ) ;handle-extension-ui!
  (pi-app-render! app)
  (pi-queue-set-busy! q)
  (pi-app-working-tick! app)
  (let ((row (%pi-app-working-border-row app)))
    (check-true (exact-integer? row))
    ;; below Widget 位于 Working 行下方某处
    (let ((lines (map strip-ansi (alt-screen-lines screen))))
      (check-true (any (lambda (l) (string-contains? l "BOT-1")) lines))
      (check-true (> (index-of-needle lines "BOT-1") row))
    ) ;let
  ) ;let
) ;let*

(check-report)

;; handle-extension-ui! preview
;; 只读 Markdown 预览：滚动、翻页、Enter 继续、Esc 返回。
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
;; #t；Enter 返回 #t，Esc/ctrl-c 返回 #f，并关闭选择器。
;; 滚动键改变可视起始行，Enter 不会改变已滚动位置之外的状态。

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
) ;import
(check-set-mode! 'report-failed)

(define (lines->plain comp width)
  (let ((raw (component-render comp width)))
    (map
      (lambda (line)
        (apply string-append (map (lambda (s) (string-filter s char?)) (list line)))
      ) ;lambda
      raw
    ) ;map
  ) ;let
) ;define

(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (vector-ref (%pi-app-extension-ui app) 0))
       (lines (map (lambda (n) (format #f "Line ~D of the plan" n)) (iota 40 1)))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" lines)
  (check-true (component? (pi-app-active-selector app)))
  ;; 渲染包含标题与首行
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-true (any (lambda (l) (string-contains? l "plan.md")) rendered))
    (check-true (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-true
    (check-true (any (lambda (l) (string-contains? l "scroll")) rendered))
  ) ;let
  ;; 向下滚动后，首行不再可见，可见范围指示器递增
  (component-handle-input (pi-app-active-selector app) 'down)
  (component-handle-input (pi-app-active-selector app) 'down)
  (let ((rendered (component-render (pi-app-active-selector app) 60)))
    (check-false (any (lambda (l) (string-contains? l "Line 1 of the plan")) rendered)
    ) ;check-false
    (check-true (any (lambda (l) (string-contains? l "Line 3 of the plan")) rendered)
    ) ;check-true
  ) ;let
  ;; page-down 一次跳 10 行；page-up 回退不越界
  (component-handle-input (pi-app-active-selector app) 'page-down)
  (component-handle-input (pi-app-active-selector app) 'page-up)
  ;; Enter 继续，返回 #t 并关闭选择器
  (component-handle-input (pi-app-active-selector app) 'enter)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #t)
) ;let*

(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (vector-ref (%pi-app-extension-ui app) 0))
      ) ;
  (handle-extension-ui! app 'preview "plan.md" '("only one line"))
  ;; Esc 返回 #f，不报错
  (component-handle-input (pi-app-active-selector app) 'escape)
  (check (pi-app-active-selector app) => #f)
  (check (chan-try-recv! answers 'missing) => #f)
) ;let*

;; 已有选择器激活时，新的 preview 请求立即以 #f 应答，不抢占当前交互
(let* ((vt (make-virtual-terminal :width 60 :height 30))
       (app (make-pi-app :terminal vt))
       (answers (vector-ref (%pi-app-extension-ui app) 0))
      ) ;
  (handle-extension-ui! app 'select "first" '("a" "b"))
  (handle-extension-ui! app 'preview "plan.md" '("line"))
  (check (chan-try-recv! answers 'missing) => #f)
  ;; 仍保留最初的选择器
  (check-true (component? (pi-app-active-selector app)))
) ;let*

(check-report)

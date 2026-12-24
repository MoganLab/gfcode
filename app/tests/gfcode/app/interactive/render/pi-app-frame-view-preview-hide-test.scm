;; pi-app-frame-lines /view 全屏隐藏与恢复 Widget
;; /view 全屏阅读器隐藏应用页脚、扩展 Status 与所有位置 Widget（above/below/legacy），
;; 回收的空间让预览正文顶到屏幕底部；Tab 切到半屏或退出后恢复。
;;
;; 语法
;; ----
;; (pi-app-frame-lines app)
;;
;; 参数
;; ----
;; app : pi-app?
;;
;; 返回值
;; ------
;; (values list pair) 当前帧的文本行列表与光标坐标。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan" "../guard")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii string)
  (liii list)
  (liii path)
  (liii tempfile)
  (liii subprocess run)
  (only (liii os) getcwd chdir)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-view)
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

;; /view 文件全屏：隐藏所有位置 Widget 与 Status，Tab 半屏恢复，退出恢复
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "plan.md")))
           (vterm (make-virtual-terminal :width 60 :height 30))
           (app (make-pi-app :terminal vterm :cwd dir :handler (lambda _ #t)))
           (lines (map (lambda (n) (format #f "Line ~D of the file" n)) (iota 40 1)))
          ) ;
      (path-write-text f (string-join lines "\n"))
      ;; 先挂上三种位置的 Widget 与 plan-mode Status
      (handle-extension-ui! app
        'status
        "plan-mode"
        "📝 plan --auto · /plan --quit: exit"
      ) ;handle-extension-ui!
      (handle-extension-ui! app 'widget "legacy" '("LEGACY"))
      (handle-extension-ui! app 'widget "top" '("TOP-W") '((placement
                                                             . aboveEditor)))
      (handle-extension-ui! app 'widget "bot" '("BOT-W") '((placement
                                                             . belowEditor)))
      ;; 打开 /view 文件阅读器（默认全屏）
      (pi-app-submit-view! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      (let-values (((frame _) (pi-app-frame-lines app)))
        ;; 全屏：帧不超终端高度
        (check-true (lines-count<= frame 30))
        ;; 全部 Widget 与 Status 被隐藏
        (check-false (contains? frame "TOP-W"))
        (check-false (contains? frame "BOT-W"))
        (check-false (contains? frame "LEGACY"))
        (check-false (contains? frame "plan --auto"))
        ;; 预览正文仍在
        (check-true (contains? frame "Line 1 of the file"))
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
      ;; Esc 退出预览：恢复
      (pi-app-handle-input! app 'escape)
      (check-false (pi-app-view-active? app))
      (let-values (((frame _) (pi-app-frame-lines app)))
        (check-true (contains? frame "TOP-W"))
        (check-true (contains? frame "BOT-W"))
      ) ;let-values
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; /view --ref 差异阅读器始终全屏：隐藏 Widget 与 Status，退出恢复

(define (check-diff-frame)
  (define (git . args)
    (check (run (cons "git" args) :stdin 'null :stdout 'discard) => 0)
  ) ;define
  (let* ((vterm (make-virtual-terminal :width 60 :height 30))
         (app (make-pi-app :terminal vterm :handler (lambda _ #t)))
        ) ;
    (handle-extension-ui! app 'status "plan-mode" "📝 plan --auto")
    (handle-extension-ui! app 'widget "legacy" '("LEGACY"))
    (handle-extension-ui! app 'widget "top" '("TOP-W") '((placement
                                                           . aboveEditor)))
    (handle-extension-ui! app 'widget "bot" '("BOT-W") '((placement
                                                           . belowEditor)))
    (git "init" "-b" "main")
    (git "config" "core.autocrlf" "false")
    (path-write-text "f.txt" "old\n")
    (git "add" "f.txt")
    (git "-c" "user.name=T" "-c" "user.email=t@e.org" "commit" "--no-gpg-sign"
      "-m" "base"
    ) ;git
    (path-write-text "f.txt" "new\n")
    (pi-app-submit-view! app "/view --ref main")
    (check-true (pi-app-view-active? app))
    (let-values (((frame _) (pi-app-frame-lines app)))
      (check-true (lines-count<= frame 30))
      (check-false (contains? frame "TOP-W"))
      (check-false (contains? frame "BOT-W"))
      (check-false (contains? frame "LEGACY"))
      (check-false (contains? frame "plan --auto"))
    ) ;let-values
    (pi-app-handle-input! app 'escape)
    (check-false (pi-app-view-active? app))
  ) ;let*
) ;define

(with-temp-dir
  (lambda (dir)
    (let ((cwd (getcwd)))
      (dynamic-wind (lambda () (chdir dir)) check-diff-frame (lambda () (chdir cwd)))
    ) ;let
  ) ;lambda
) ;with-temp-dir

(check-report)

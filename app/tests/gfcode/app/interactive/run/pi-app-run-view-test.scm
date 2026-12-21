;; pi-app-run
;; /view 集成测试：阅读器全屏渲染、Esc 隔离后台任务。
;;
;; 语法
;; ----
;; (pi-app-run app)
;;
;; 参数
;; ----
;; app 使用虚拟终端、可控队列与 mock 处理器。
;;
;; 返回值
;; ----
;; 退出时返回 #t；阅读器激活时 Esc 仅关闭阅读器，busy 不发 abort 信号。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii string)
  (liii path)
  (liii tempfile)
  (liii tui)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-view)
  (gfcode app interactive run)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

;; 1. /view 打开阅读器，渲染包含文件名与正文，Esc 关闭后退出
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "demo.py")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
          ) ;
      (path-write-text f "def f():\n    return 1\n")
      (pi-app-submit! app (string-append "/view " f))
      (pi-app-render! app)
      (let ((plain (map strip-ansi (alt-screen-lines (pi-app-screen app)))))
        (check-true (any (lambda (l) (string-contains? l "demo.py")) plain))
        (check-true (any (lambda (l) (string-contains? l "def")) plain))
      ) ;let
      (pi-app-handle-input! app 'escape)
      (check-false (pi-app-view-active? app))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 2. busy 时 /view 打开，Esc 不发 abort 信号
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.txt")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
           (q (pi-app-queue app))
          ) ;
      (path-write-text f "hello\n")
      (pi-queue-set-busy! q)
      (pi-app-submit! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      (pi-app-handle-input! app 'escape)
      (check-false (pi-app-view-active? app))
      (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
      (check-true (pi-queue-busy? q))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 3. 阅读器激活时输入不发给编辑器也不提交消息
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.txt")))
           (submitted #f)
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda (a m) (set! submitted m)))
           ) ;app
          ) ;
      (path-write-text f "hello\n")
      (pi-app-submit! app (string-append "/view " f))
      ;; j/k/字符都不应提交消息
      (pi-app-handle-input! app "j")
      (pi-app-handle-input! app "k")
      (pi-app-handle-input! app "x")
      (check-false submitted)
      (check-true (pi-app-view-active? app))
      (pi-app-handle-input! app 'escape)
      (check-false submitted)
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)

;; pi-app-handle-view-escape!
;; 在 /view 阅读器激活时，仅关闭阅读器，不发送 abort 信号中断后台任务。
;;
;; 语法
;; ----
;; (pi-app-handle-view-escape! app)
;;
;; 参数
;; ----
;; app : pi-app?
;;
;; 返回值
;; ----
;; 无返回值；副作用为触发阅读器的 Esc 退出。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii go)
  (liii path)
  (liii tempfile)
  (liii tui)
  (liii pi agent queue)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-view)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)

;; 阅读器激活时调用 Esc 仅关闭阅读器
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.txt")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
           (q (pi-app-queue app))
          ) ;
      (path-write-text f "hi\n")
      (pi-app-submit! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      ;; busy 时 Esc 不中止任务
      (pi-queue-set-busy! q)
      (pi-app-handle-view-escape! app)
      (check-false (pi-app-view-active? app))
      (check (chan-try-recv! (pi-app-abort-chan app) #f) => #f)
      (check-true (pi-queue-busy? q))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 非阅读器激活时调用无效果
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda _ #t)))
      ) ;
  (pi-app-handle-view-escape! app)
  (check-false (pi-app-view-active? app))
) ;let*

(check-report)

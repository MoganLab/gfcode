;; pi-app-suspend-view!
;; 暂存当前 /view 阅读器并释放 active-selector，供后台交互请求展示。
;;
;; 语法
;; ----
;; (pi-app-suspend-view! app)
;;
;; 参数
;; ----
;; app : pi-app?
;;
;; 返回值
;; ----
;; 无返回值；副作用为缓存阅读器并清空 active-selector。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii path)
  (liii tempfile)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-view)
) ;import
(check-set-mode! 'report-failed)

;; 无阅读器时调用无效果
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda _ #t)))
      ) ;
  (pi-app-suspend-view! app)
  (check-false (pi-app-view-suspended? app))
) ;let*

;; 有阅读器时暂存并释放 active-selector
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.txt")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
          ) ;
      (path-write-text f "hi\n")
      (pi-app-submit! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      (pi-app-suspend-view! app)
      (check-false (pi-app-view-active? app))
      (check-true (pi-app-view-suspended? app))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)

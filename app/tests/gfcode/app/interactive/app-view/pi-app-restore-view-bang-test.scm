;; pi-app-restore-view!
;; 恢复被挂起的 /view 阅读器到 active-selector。
;;
;; 语法
;; ----
;; (pi-app-restore-view! app)
;;
;; 参数
;; ----
;; app : pi-app?
;;
;; 返回值
;; ----
;; 无返回值；副作用为恢复阅读器并清空缓存。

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
  (gfcode app interactive app)
  (gfcode app interactive app-submit)
  (gfcode app interactive app-view)
  (gfcode app interactive extension-ui)
) ;import
(check-set-mode! 'report-failed)

;; 无挂起时调用无效果
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda _ #t)))
      ) ;
  (pi-app-restore-view! app)
  (check-false (pi-app-view-active? app))
) ;let*

;; 挂起后恢复
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.txt")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
          ) ;
      (path-write-text f "hi\n")
      (pi-app-submit! app (string-append "/view " f))
      (handle-extension-ui! app 'select "choose" '("one"))
      (check-true (pi-app-view-suspended? app))
      (pi-app-handle-input! app 'enter)
      (check-true (pi-app-view-active? app))
      (check-false (pi-app-view-suspended? app))
      (pi-app-handle-input! app 'escape)
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)

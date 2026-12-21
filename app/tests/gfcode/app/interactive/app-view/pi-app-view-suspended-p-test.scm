;; pi-app-view-suspended?
;; 判定 /view 阅读器是否被后台交互请求临时挂起。
;;
;; 语法
;; ----
;; (pi-app-view-suspended? app)
;;
;; 参数
;; ----
;; app : pi-app?
;;
;; 返回值
;; ----
;; #t 当有被暂存的阅读器组件，否则 #f。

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

;; 初始无挂起
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda _ #t)))
      ) ;
  (check-false (pi-app-view-suspended? app))
) ;let*

;; 打开阅读器后未挂起
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.txt")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
          ) ;
      (path-write-text f "hi\n")
      (pi-app-submit! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      (check-false (pi-app-view-suspended? app))
      ;; 后台选择请求挂起阅读器
      (handle-extension-ui! app 'select "choose" '("one" "two"))
      (check-false (pi-app-view-active? app))
      (check-true (pi-app-view-suspended? app))
      ;; 回答后恢复
      (pi-app-handle-input! app 'enter)
      (check-true (pi-app-view-active? app))
      (check-false (pi-app-view-suspended? app))
      (pi-app-handle-input! app 'escape)
    ) ;let*
  ) ;lambda
) ;with-temp-dir

(check-report)

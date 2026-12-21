;; pi-app-view-active?
;; 判定当前激活的选择器是否为 /view 阅读器。
;;
;; 语法
;; ----
;; (pi-app-view-active? app)
;;
;; 参数
;; ----
;; app : pi-app?
;;
;; 返回值
;; ----
;; #t 当 active-selector 为带 'view 标记的组件，否则 #f。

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

;; 无激活选择器时返回 #f
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app (make-pi-app :terminal vt :handler (lambda _ #t)))
      ) ;
  (check-false (pi-app-view-active? app))
) ;let*

;; 打开 /view 后返回 #t，Esc 关闭后返回 #f
(with-temp-dir
  (lambda (dir)
    (let* ((f (path->string (path-join dir "a.py")))
           (vt (make-virtual-terminal :width 80 :height 24))
           (app (make-pi-app :terminal vt :cwd dir :handler (lambda _ #t)))
          ) ;
      (path-write-text f "x = 1\n")
      (pi-app-submit! app (string-append "/view " f))
      (check-true (pi-app-view-active? app))
      (pi-app-handle-input! app 'escape)
      (check-false (pi-app-view-active? app))
    ) ;let*
  ) ;lambda
) ;with-temp-dir

;; 其他选择器（如 /model）激活时返回 #f
(let* ((vt (make-virtual-terminal :width 80 :height 24))
       (app
         (make-pi-app
           :terminal vt
           :models   '(((provider . "google") (id . "g") (name . "G")))
           :handler  (lambda _ #t)
         ) ;make-pi-app
       ) ;app
      ) ;
  (pi-app-submit! app "/model")
  (check-true (component? (pi-app-active-selector app)))
  (check-false (pi-app-view-active? app))
) ;let*

(check-report)

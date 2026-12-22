;; pi-app-sync-todos-snapshot!
;; 同步或清除 Todo 结构化快照。
;;
;; 语法
;; ----
;; (pi-app-sync-todos-snapshot! app value)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; value : list? or #f
;; 非空快照列表写入状态；#f、空列表或非列表触发清理。
;;
;; 返回值
;; ----
;; #t，表示同步或清理已完成。

(set! *load-path*
  (append '("../app" "../code" "../agent" "../ai" "../gfsh" "../bash"
            "../highlight" "../view" "../plan" "../guard")
    *load-path*
  ) ;append
) ;set!
(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
  (gfcode app interactive app-todos)
) ;import
(check-set-mode! 'report-failed)

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (entries '(((id . 1) (title . "A") (status . pending))))
      ) ;
  (check (pi-app-sync-todos-snapshot! app entries) => #t)
  (check (%pi-app-todos-snapshot app) => entries)
  (pi-app-open-todos! app)
  (check-true (pi-app-todos-active? app))
  (check (pi-app-sync-todos-snapshot! app '()) => #t)
  (check (%pi-app-todos-snapshot app) => #f)
  (check-false (pi-app-todos-active? app))
  (pi-app-sync-todos-snapshot! app entries)
  (pi-app-sync-todos-snapshot! app #f)
  (check (%pi-app-todos-snapshot app) => #f)
) ;let*

(check-report)

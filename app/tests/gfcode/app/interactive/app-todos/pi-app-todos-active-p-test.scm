;; pi-app-todos-active?
;; 判断当前激活选择器是否为 /todos 完整清单预览。
;;
;; 语法
;; ----
;; (pi-app-todos-active? app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; boolean?，是 Todo 详情预览时为 #t，其余情况为 #f。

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
  (gfcode app interactive app-plan-review)
  (gfcode app interactive state)
  (gfcode app interactive app-todos)
) ;import
(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check-false (pi-app-todos-active? app))
  (pi-app-sync-todos-snapshot! app '(((id . 1) (title . "A") (status . pending))))
  (pi-app-open-todos! app)
  (check-true (pi-app-todos-active? app))
  (pi-app-handle-input! app 'enter)
  (check-false (pi-app-todos-active? app))
  (pi-app-open-plan-review! app '("# 计划") (lambda (x) #t))
  (check-false (pi-app-todos-active? app))
) ;let

(check-report)

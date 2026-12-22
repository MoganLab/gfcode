;; pi-app-clear-todos-snapshot!
;; 清除 Todo 快照并关闭已打开的完整清单详情，不影响其他选择器。
;;
;; 语法
;; ----
;; (pi-app-clear-todos-snapshot! app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; #t，表示快照已清空且当前激活的 Todo 详情已关闭。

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
  (gfcode app interactive extension-ui)
  (gfcode app interactive state)
  (gfcode app interactive app-todos)
) ;import
(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (pi-app-sync-todos-snapshot! app '(((id . 1) (title . "A") (status . pending))))
  (pi-app-open-todos! app)
  (check-true (pi-app-todos-active? app))
  (check (pi-app-clear-todos-snapshot! app) => #t)
  (check (%pi-app-todos-snapshot app) => #f)
  (check-false (pi-app-todos-active? app))
  (check (pi-app-active-selector app) => #f)
  ;; 其他选择器不被误关
  (handle-extension-ui! app 'select "choose" '("one" "two"))
  (pi-app-clear-todos-snapshot! app)
  (check-true (component? (pi-app-active-selector app)))
  (pi-app-handle-input! app 'escape)
) ;let

(check-report)

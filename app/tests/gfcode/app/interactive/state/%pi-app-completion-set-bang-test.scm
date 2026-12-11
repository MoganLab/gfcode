;; %pi-app-completion-set!
;; 更新补全状态。
;; 语法
;; ----
;; (%pi-app-completion-set! app state)
;; 参数
;; ----
;; app 为应用，state 为菜单快照或 #f。
;; 返回值
;; ----
;; 未指定；清空后不再有菜单。
(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import
(check-set-mode! 'report-failed)
(let ((app (make-pi-app :terminal (make-virtual-terminal))))
  (pi-app-handle-input! app "/")
  (check-true (pair? (%pi-app-completion app)))
  (%pi-app-completion-set! app #f)
  (check (pi-app-completion-menu app) => #f)
) ;let

(check-report)

;; pi-app-completion-menu
;; 读取当前菜单组件。
;; 语法
;; ----
;; (pi-app-completion-menu app)
;; 参数
;; ----
;; app : 应用实例。
;; 返回值
;; ----
;; 菜单组件或 #f。

(import (scheme base)
  (liii check)
  (liii tui)
  (liii pi app interactive app)
  (liii pi app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal))))
  (check (pi-app-completion-menu app) => #f)
  (pi-app-handle-input! app "/")
  (check-true (component? (pi-app-completion-menu app)))
  (check-true (eq? (pi-app-completion-menu app) (pi-app-slash-command-menu app)))
) ;let

(check-report)

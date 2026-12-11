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
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal))))
  (check (pi-app-completion-menu app) => #f)
  (pi-app-handle-input! app "/")
  (check-true (component? (pi-app-completion-menu app)))
  (check-true (eq? (pi-app-completion-menu app) (pi-app-slash-command-menu app)))
) ;let

;; completion alist 缺 'menu 键时返回 #f，不应 (cdr #f) 崩溃
(let ((app (make-pi-app :terminal (make-virtual-terminal))))
  (%pi-app-completion-set! app '((context path "")))
  (check-false (pi-app-completion-menu app))
) ;let

;; %pi-app-completion 为 #f 时返回 #f
(let ((app (make-pi-app :terminal (make-virtual-terminal))))
  (%pi-app-completion-set! app #f)
  (check-false (pi-app-completion-menu app))
) ;let

(check-report)

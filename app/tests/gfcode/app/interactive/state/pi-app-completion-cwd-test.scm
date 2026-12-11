;; pi-app-completion-cwd
;; 读取应用启动目录。
;; 语法
;; ----
;; (pi-app-completion-cwd app)
;; 参数
;; ----
;; app : 应用实例。
;; 返回值
;; ----
;; 启动时保存的目录。

(import (scheme base)
  (liii check)
  (liii os)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal))))
  (check (pi-app-completion-cwd app) => (getcwd))
) ;let

(check-report)

;; pi-app-add-status-message!
;; 在 TUI 对话区域追加状态提示。
;;
;; 语法
;; ----
;; (pi-app-add-status-message! app msg)
;;
;; 参数
;; ----
;; app : pi-app?，交互式应用实例。
;; msg : string，状态提示文本。
;;
;; 返回值
;; ----
;; 无指定返回值。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (only (gfcode app interactive app-events) pi-app-add-status-message!)
) ;import
(check-set-mode! 'report-failed)
(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (pi-app-add-status-message! app "load-skills: 2 ms")
  (check (length (pi-app-chat app)) => 1)
) ;let

(check-report)

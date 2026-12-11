;; pi-app-prompt-history-seeded?
;; 判定磁盘 prompt 历史是否已经灌入过编辑器历史。
;;
;; 语法
;; ----
;; (pi-app-prompt-history-seeded? app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; boolean
;; 已灌入过返回 #t，否则返回 #f。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check (pi-app-prompt-history-seeded? app) => #f)
) ;let

(check-report)

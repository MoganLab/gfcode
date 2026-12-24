;; %pi-app-pending-bash-count
;; 读取应用状态字段中记录的 pending bash 工具计数。
;;
;; 语法
;; ----
;; (%pi-app-pending-bash-count app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ------
;; exact-integer?
;; 当前记录的 pending bash 工具数量，初始为 0。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (check (%pi-app-pending-bash-count app) => 0)
  (%pi-app-pending-bash-count-set! app 3)
  (check (%pi-app-pending-bash-count app) => 3)
) ;let

(check-report)

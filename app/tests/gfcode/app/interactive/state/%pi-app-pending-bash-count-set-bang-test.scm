;; %pi-app-pending-bash-count-set!
;; 设置应用状态字段中的 pending bash 工具计数。
;;
;; 语法
;; ----
;; (%pi-app-pending-bash-count-set! app n)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;; n : exact-integer?
;; 要写入的非负整数计数。
;;
;; 返回值
;; ------
;; unspecified
;; 返回值未指定。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24))))
  (%pi-app-pending-bash-count-set! app 5)
  (check (%pi-app-pending-bash-count app) => 5)
) ;let

(check-report)

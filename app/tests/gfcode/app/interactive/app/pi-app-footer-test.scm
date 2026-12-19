;; pi-app-footer
;; 读取交互式应用的页脚组件（供测试断言上下文窗口等页脚状态）。
;;
;; 语法
;; ----
;; (pi-app-footer app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; pi-footer?
;; 页脚组件实例。

(import (scheme base)
  (liii check)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive footer)
) ;import

(check-set-mode! 'report-failed)

;; 1. 返回页脚组件，且与构造时传入的上下文窗口一致
(let* ((app (make-pi-app
              :terminal       (make-virtual-terminal :width 80 :height 24)
              :context-window 1048576
            ) ;make-pi-app
       ) ;app
       (ft (pi-app-footer app))
      ) ;
  (check-true (pi-footer? ft))
  (check (pi-footer-context-window ft) => 1048576)
) ;let*

(check-report)

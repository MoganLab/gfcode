;; pi-app-plan-control-chan
;; 获取规划专用控制通道字段。
;;
;; 语法
;; ----
;; (pi-app-plan-control-chan app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ----
;; chan?
;; 规划专用控制通道，生成期间前台写入模式切换与退出指令，
;; lifecycle 在 before_agent_start 与 agent_end 前排空应用。

(import (scheme base)
  (liii check)
  (liii go)
  (liii tui)
  (gfcode app interactive app)
  (gfcode app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
      ) ;
  (check-true (chan? (pi-app-plan-control-chan app)))
) ;let*

(check-report)

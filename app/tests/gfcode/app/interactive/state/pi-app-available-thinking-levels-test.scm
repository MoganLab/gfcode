;; pi-app-available-thinking-levels
;; 获取当前应用实例支持的思考级别字符串列表。
;;
;; 语法
;; ----
;; (pi-app-available-thinking-levels app)
;;
;; 参数
;; ----
;; app : pi-app?
;; 交互式应用实例。
;;
;; 返回值
;; ------
;; list of string
;; 支持的思考级别名称列表。

(import (scheme base) (liii check) (liii tui) (gfcode app interactive app))

(check-set-mode! 'report-failed)

;; 1. 验证获取到的思考级别为空列表
(let* ((app (make-pi-app :terminal (make-virtual-terminal :width 80 :height 24)))
       (levels (pi-app-available-thinking-levels app))
      ) ;
  (check-true (list? levels))
  (check levels => '())
) ;let*

(check-report)

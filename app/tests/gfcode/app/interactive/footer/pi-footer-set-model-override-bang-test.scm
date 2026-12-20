;; pi-footer-set-model-override!
;; 设置临时模型标签，保留普通模型和用户后续的选择。
;;
;; 语法
;; ----
;; (pi-footer-set-model-override! comp provider model supports?)
;;
;; 参数
;; ----
;; comp : 页脚组件。
;; provider、model : 临时供应商和模型；model 为 #f 时清除覆盖。
;; supports? : 临时模型是否支持思考等级。
;;
;; 返回值
;; ----
;; 未指定。切换或清除覆盖会清空上一条链的实际节点。

(import (scheme base)
  (liii check)
  (liii string)
  (liii tui component)
  (gfcode app interactive footer)
) ;import
(check-set-mode! 'report-failed)

(define footer
  (make-pi-footer :provider "stub" :model "A" :thinking-level "high")
) ;define

(define (shows? text)
  (string-contains? (cadr (component-render footer 120)) text)
) ;define

(pi-footer-set-model-override! footer "all-in-one" "best" #t)
(pi-footer-set-model! footer "other" "B" #t)
(check (shows? "all-in-one/best") => #t)
(pi-footer-set-active-node! footer '("stub" "planner" "low"))
(pi-footer-set-model-override! footer "stub" "A" #f)
(check (pi-footer-active-node footer) => #f)
(check (shows? "(stub) A") => #t)
(check (shows? "high") => #f)
(pi-footer-set-model-override! footer #f #f #f)
(check (shows? "(other) B • high") => #t)

(check-report)

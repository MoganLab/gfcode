;; review-ok-findings
;; 获取未格式化的审查结果。
;;
;; 语法
;; ----
;; (review-ok-findings result)
;;
;; 参数
;; ----
;; result : review-ok
;;
;; 返回值
;; ----
;; 构造时传入的问题列表（可以为空）；文本报告返回 #f。
(import (liii check) (liii pi code core extension-result))
(check-set-mode! 'report-failed)
(check (review-ok-findings (make-review-ok '(1 2))) => '(1 2))
(check (review-ok-findings (make-review-ok :findings '())) => '())
(check (review-ok-findings (make-review-ok "rep")) => #f)

(check-report)

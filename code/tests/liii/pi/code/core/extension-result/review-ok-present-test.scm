;; review-ok-present
;; 读取隔离窗口结束后执行的展示回调。
;;
;; 语法
;; ----
;; (review-ok-present result)
;;
;; 参数
;; ----
;; result : review-ok
;;
;; 返回值
;; ----
;; procedure 或 #f；读取时不执行。
(import (liii check) (liii pi code core extension-result))
(check-set-mode! 'report-failed)
(check (review-ok-present (make-review-ok "text")) => #f)
(check
 ((review-ok-present (make-review-ok '(1) car)) '(2))
 =>
 2
) ;check

(check-report)

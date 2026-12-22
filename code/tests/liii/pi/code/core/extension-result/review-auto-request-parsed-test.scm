;; review-auto-request-parsed
;; 获取自动审查请求的基础参数。
;;
;; 语法
;; ----
;; (review-auto-request-parsed r)
;;
;; 参数
;; ----
;; r : review-auto-request
;;
;; 返回值
;; ----
;; alist

(import (liii check) (liii pi code core extension-result))

(check-set-mode! 'report-failed)

(check
  (review-auto-request-parsed (make-review-auto-request '((a . 1)) '() '() #f #f))
  =>
  '((a . 1))
) ;check

(check-report)

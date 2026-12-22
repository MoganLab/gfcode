;; review-auto-request-review-config
;; 获取自动审查请求的只读审查配置。
;;
;; 语法
;; ----
;; (review-auto-request-review-config r)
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
  (review-auto-request-review-config (make-review-auto-request '() '() '((r . 1)) #f #f)
  ) ;review-auto-request-review-config
  =>
  '((r . 1))
) ;check

(check-report)

;; review-auto-request-config
;; 获取自动审查请求的修复会话配置。
;;
;; 语法
;; ----
;; (review-auto-request-config r)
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
  (review-auto-request-config (make-review-auto-request '() '((c . 1)) '() #f #f))
  =>
  '((c . 1))
) ;check

(check-report)

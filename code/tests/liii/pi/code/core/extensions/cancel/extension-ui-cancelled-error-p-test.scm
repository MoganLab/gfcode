;; extension-ui-cancelled-error?
;; 判断错误标签是否表示扩展 UI 请求被取消。
;;
;; 语法
;; ----
;; (extension-ui-cancelled-error? err)
;;
;; 参数
;; ----
;; err : any
;; 错误标签。
;;
;; 返回值
;; ----
;; boolean?
;; 当 err 为 %extension-ui-cancelled-error-tag 时返回 #t，否则返回 #f。

(import (scheme base)
  (liii check)
  (liii pi code core extensions cancel)
) ;import
(check-set-mode! 'report-failed)

(check-true (extension-ui-cancelled-error? %extension-ui-cancelled-error-tag))
(check-true (extension-ui-cancelled-error? 'extension-ui-cancelled))
(check-false (extension-ui-cancelled-error? 'other-error))
(check-false (extension-ui-cancelled-error? #f))

(check-report)

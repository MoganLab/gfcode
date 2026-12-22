;; extension-custom-request-id
;; 读取请求 ID。
;;
;; 语法
;; ----
;; (extension-custom-request-id ...)
;;
;; 参数
;; ----
;; req : extension-custom-request
;; 请求记录。
;;
;; 返回值
;; ----
;; string
;; 请求 ID。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (extension-custom-request-id (make-extension-custom-request "f" "fac" (quote ()))) => "f")

(check-report)

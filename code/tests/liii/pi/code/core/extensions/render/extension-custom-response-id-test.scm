;; extension-custom-response-id
;; 读取响应关联的请求 ID。
;;
;; 语法
;; ----
;; (extension-custom-response-id ...)
;;
;; 参数
;; ----
;; resp : extension-custom-response
;; 响应记录。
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

(check (extension-custom-response-id (make-extension-custom-response "r")) => "r")

(check-report)

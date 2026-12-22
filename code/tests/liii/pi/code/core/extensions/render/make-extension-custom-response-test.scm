;; make-extension-custom-response
;; 构造通用 custom UI 响应记录。
;;
;; 语法
;; ----
;; (make-extension-custom-response ...)
;;
;; 参数
;; ----
;; id : string
;; 响应关联的请求 ID。
;; value : any（缺省 #f）
;;
;; 返回值
;; ----
;; extension-custom-response
;; 新建的响应记录。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check-true (extension-custom-response? (make-extension-custom-response "r")))

(check-report)

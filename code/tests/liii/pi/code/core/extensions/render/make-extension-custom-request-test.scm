;; make-extension-custom-request
;; 构造通用 custom UI 请求记录。
;;
;; 语法
;; ----
;; (make-extension-custom-request ...)
;;
;; 参数
;; ----
;; id : string
;; 请求 ID。
;; factory-name : string
;; 工厂名。
;; args : list（缺省 '()）
;; reply : 通道或 #f
;;
;; 返回值
;; ----
;; extension-custom-request
;; 新建的请求记录。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check-true (extension-custom-request? (make-extension-custom-request "f" "fac" '()))
) ;check-true

(check-report)

;; extension-custom-request-factory-name
;; 读取工厂名。
;;
;; 语法
;; ----
;; (extension-custom-request-factory-name ...)
;;
;; 参数
;; ----
;; req : extension-custom-request
;; 请求记录。
;;
;; 返回值
;; ----
;; string
;; 工厂名。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check (extension-custom-request-factory-name (make-extension-custom-request "id" "qf" '())
       ) ;extension-custom-request-factory-name
  =>
  "qf"
) ;check

(check-report)

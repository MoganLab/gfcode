;; extension-custom-response-value
;; 读取响应回传的值。
;;
;; 语法
;; ----
;; (extension-custom-response-value ...)
;;
;; 参数
;; ----
;; resp : extension-custom-response
;; 响应记录。
;;
;; 返回值
;; ----
;; any
;; 回传值，缺省为 #f。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (extension-custom-response-value (make-extension-custom-response "r" :value 42)) => 42)

(check-report)

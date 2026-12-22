;; extension-custom-request-args
;; 读取请求的可序列化参数，缺省为空列表。
;;
;; 语法
;; ----
;; (extension-custom-request-args ...)
;;
;; 参数
;; ----
;; req : extension-custom-request
;; 请求记录。
;;
;; 返回值
;; ----
;; list
;; 可序列化参数。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check (extension-custom-request-args (make-extension-custom-request "f" "facs" (list 1 2))
       ) ;extension-custom-request-args
  =>
  (list 1 2)
) ;check

(check-report)

;; extension-custom-request-reply
;; 读取请求的回答通道。
;;
;; 语法
;; ----
;; (extension-custom-request-reply ...)
;;
;; 参数
;; ----
;; req : extension-custom-request
;; 请求记录。
;;
;; 返回值
;; ----
;; any
;; 回答通道，缺省为 #f。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(let ((ch #f))
  (check (extension-custom-request-reply (make-extension-custom-request "f" "fac" '() :reply ch)
         ) ;extension-custom-request-reply
    =>
    ch
  ) ;check
) ;let

(check-report)

;; extension-custom-request?
;; 判断对象是否为 extension-custom-request 记录。
;;
;; 语法
;; ----
;; (extension-custom-request? ...)
;;
;; 参数
;; ----
;; obj : any
;; 任意对象。
;;
;; 返回值
;; ----
;; #t/#f

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check-true (extension-custom-request? (make-extension-custom-request "f" "fac" (quote ()))))

(check-report)

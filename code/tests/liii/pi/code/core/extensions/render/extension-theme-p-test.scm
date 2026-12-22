;; extension-theme?
;; 判断对象是否为 extension-theme 记录。
;;
;; 语法
;; ----
;; (extension-theme? ...)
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

(check-true (extension-theme? (make-extension-theme)))

(check-report)

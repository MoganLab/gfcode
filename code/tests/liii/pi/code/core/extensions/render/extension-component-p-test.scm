;; extension-component?
;; 判断对象是否为 extension-component 记录。
;;
;; 语法
;; ----
;; (extension-component? ...)
;;
;; 参数
;; ----
;; obj : any
;; 任意对象。
;;
;; 返回值
;; ----
;; #t/#f

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check-true
  (extension-component? (make-extension-component :render (lambda (w) '())))
) ;check-true

(check-report)

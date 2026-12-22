;; extension-component-factory?
;; 判断对象是否为 extension-component-factory 记录。
;;
;; 语法
;; ----
;; (extension-component-factory? ...)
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

(check-true (extension-component-factory? (make-extension-component-factory "f"))
) ;check-true

(check-report)

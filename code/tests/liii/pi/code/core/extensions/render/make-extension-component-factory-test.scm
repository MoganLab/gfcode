;; make-extension-component-factory
;; 构造命名组件工厂记录。
;;
;; 语法
;; ----
;; (make-extension-component-factory ...)
;;
;; 参数
;; ----
;; name : string
;; 工厂名。
;; source/make : any
;;
;; 返回值
;; ----
;; extension-component-factory
;; 新建的工厂记录。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check-true (extension-component-factory? (make-extension-component-factory "f"))
) ;check-true

(check-report)

;; extension-component-factory-name
;; 读取工厂名称。
;;
;; 语法
;; ----
;; (extension-component-factory-name ...)
;;
;; 参数
;; ----
;; factory : extension-component-factory
;; 工厂记录。
;;
;; 返回值
;; ----
;; string
;; 工厂名。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (extension-component-factory-name (make-extension-component-factory "q")) => "q")

(check-report)

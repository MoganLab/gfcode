;; extension-component-factory-make
;; 读取工厂的组件构造过程。
;;
;; 语法
;; ----
;; (extension-component-factory-make ...)
;;
;; 参数
;; ----
;; factory : extension-component-factory
;; 工厂记录。
;;
;; 返回值
;; ----
;; procedure 或 #f
;; 组件构造过程。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(let ((mk (lambda args (quote comp)))) (check (extension-component-factory-make (make-extension-component-factory "q" :make mk)) => mk))

(check-report)

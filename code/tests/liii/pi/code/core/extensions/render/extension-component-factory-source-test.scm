;; extension-component-factory-source
;; 读取工厂来源标记。
;;
;; 语法
;; ----
;; (extension-component-factory-source ...)
;;
;; 参数
;; ----
;; factory : extension-component-factory
;; 工厂记录。
;;
;; 返回值
;; ----
;; any
;; 来源标记，缺省为 #f。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check (extension-component-factory-source (make-extension-component-factory "q" :source "ext")
       ) ;extension-component-factory-source
  =>
  "ext"
) ;check

(check-report)

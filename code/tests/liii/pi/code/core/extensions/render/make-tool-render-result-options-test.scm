;; make-tool-render-result-options
;; 构造工具结果渲染选项记录。
;;
;; 语法
;; ----
;; (make-tool-render-result-options ...)
;;
;; 参数
;; ----
;; expanded? : #t/#f（缺省 #f）
;; is-partial? : #t/#f（缺省 #f）
;;
;; 返回值
;; ----
;; tool-render-result-options
;; 新建的渲染选项记录。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check-true (tool-render-result-options? (make-tool-render-result-options)))

(check-report)

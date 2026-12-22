;; tool-render-result-options?
;; 判断对象是否为 tool-render-result-options 记录。
;;
;; 语法
;; ----
;; (tool-render-result-options? ...)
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

(check-true (tool-render-result-options? (make-tool-render-result-options)))

(check-report)

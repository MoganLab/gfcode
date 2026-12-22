;; tool-render-context?
;; 判断对象是否为 tool-render-context 记录。
;;
;; 语法
;; ----
;; (tool-render-context? ...)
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

(check-true (tool-render-context? (make-tool-render-context)))

(check-report)

;; tool-render-context-expanded?
;; 读取是否已展开标记。
;;
;; 语法
;; ----
;; (tool-render-context-expanded? ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; #t/#f

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (tool-render-context-expanded? (make-tool-render-context :expanded? #t)) => #t)

(check-report)

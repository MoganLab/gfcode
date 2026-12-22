;; tool-render-context-args-complete?
;; 读取参数是否已完整标记。
;;
;; 语法
;; ----
;; (tool-render-context-args-complete? ...)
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

(check (tool-render-context-args-complete? (make-tool-render-context :args-complete? #t)) => #t)

(check-report)

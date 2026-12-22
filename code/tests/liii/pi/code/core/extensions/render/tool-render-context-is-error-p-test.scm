;; tool-render-context-is-error?
;; 读取是否为错误结果标记。
;;
;; 语法
;; ----
;; (tool-render-context-is-error? ...)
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

(check (tool-render-context-is-error? (make-tool-render-context :is-error? #t)) => #t)

(check-report)

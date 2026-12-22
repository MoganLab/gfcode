;; tool-render-context-is-partial?
;; 读取是否为增量分片标记。
;;
;; 语法
;; ----
;; (tool-render-context-is-partial? ...)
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

(check (tool-render-context-is-partial? (make-tool-render-context :is-partial? #t)) => #t)

(check-report)

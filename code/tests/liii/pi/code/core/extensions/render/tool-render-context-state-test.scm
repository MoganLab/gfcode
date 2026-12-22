;; tool-render-context-state
;; 读取渲染上下文的共享状态。
;;
;; 语法
;; ----
;; (tool-render-context-state ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; any
;; 共享状态，缺省为 #f。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (tool-render-context-state (make-tool-render-context :state 'st)) => 'st)

(check-report)

;; tool-render-context-output-pad
;; 读取输出内边距列数，缺省为 1。
;;
;; 语法
;; ----
;; (tool-render-context-output-pad ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; integer
;; 内边距列数。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (tool-render-context-output-pad (make-tool-render-context)) => 1)

(check-report)

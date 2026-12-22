;; tool-render-context-duration-ms
;; 读取执行耗时（毫秒）。
;;
;; 语法
;; ----
;; (tool-render-context-duration-ms ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; any
;; 耗时毫秒，缺省为 #f。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (tool-render-context-duration-ms (make-tool-render-context :duration-ms 42)) => 42)

(check-report)

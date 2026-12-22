;; tool-render-context-tool-call-id
;; 读取渲染上下文关联的工具调用 ID。
;;
;; 语法
;; ----
;; (tool-render-context-tool-call-id ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; any
;; 工具调用 ID，缺省为 #f。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (tool-render-context-tool-call-id (make-tool-render-context :tool-call-id "c1")) => "c1")

(check-report)

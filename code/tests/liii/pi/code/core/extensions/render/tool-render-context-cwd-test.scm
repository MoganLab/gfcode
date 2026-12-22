;; tool-render-context-cwd
;; 读取渲染上下文的工作目录，缺省为 "."。
;;
;; 语法
;; ----
;; (tool-render-context-cwd ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; string
;; 工作目录。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check (tool-render-context-cwd (make-tool-render-context)) => ".")

(check-report)

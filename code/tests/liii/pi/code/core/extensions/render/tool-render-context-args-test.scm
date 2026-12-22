;; tool-render-context-args
;; 读取渲染上下文的调用参数。
;;
;; 语法
;; ----
;; (tool-render-context-args ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; any
;; 调用参数，缺省为 #f。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check
  (tool-render-context-args (make-tool-render-context :args '((q . 1))))
  =>
  '((q . 1))
) ;check

(check-report)

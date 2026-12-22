;; tool-render-context-invalidate
;; 读取渲染上下文的重绘回调过程。
;;
;; 语法
;; ----
;; (tool-render-context-invalidate ...)
;;
;; 参数
;; ----
;; ctx : tool-render-context
;; 渲染上下文。
;;
;; 返回值
;; ----
;; procedure 或 #f
;; 重绘回调。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(let ((n 0))
  (let ((ctx (make-tool-render-context :invalidate (lambda () (set! n (+ n 1))))))
    ((tool-render-context-invalidate ctx))
    (check n => 1)
  ) ;let
) ;let

(check-report)

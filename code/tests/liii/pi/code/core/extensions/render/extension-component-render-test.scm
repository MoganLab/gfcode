;; extension-component-render
;; 读取组件的渲染过程。
;;
;; 语法
;; ----
;; (extension-component-render ...)
;;
;; 参数
;; ----
;; comp : extension-component
;; 组件记录。
;;
;; 返回值
;; ----
;; procedure 或 #f
;; 渲染过程。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(let ((r (lambda (w) 'lines))) (check (extension-component-render (make-extension-component :render r)) => r))

(check-report)

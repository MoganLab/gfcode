;; extension-component-handle-mouse
;; 读取组件的鼠标处理过程。
;;
;; 语法
;; ----
;; (extension-component-handle-mouse ...)
;;
;; 参数
;; ----
;; comp : extension-component
;; 组件记录。
;;
;; 返回值
;; ----
;; procedure 或 #f
;; 鼠标处理过程。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(let ((h (lambda (ev) #t)))
  (check (extension-component-handle-mouse (make-extension-component :handle-mouse h))
    =>
    h
  ) ;check
) ;let

(check-report)

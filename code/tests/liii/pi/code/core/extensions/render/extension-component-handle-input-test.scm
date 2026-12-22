;; extension-component-handle-input
;; 读取组件的按键处理过程。
;;
;; 语法
;; ----
;; (extension-component-handle-input ...)
;;
;; 参数
;; ----
;; comp : extension-component
;; 组件记录。
;;
;; 返回值
;; ----
;; procedure 或 #f
;; 按键处理过程。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(let ((h (lambda (k) #t)))
  (check (extension-component-handle-input (make-extension-component :handle-input h))
    =>
    h
  ) ;check
) ;let

(check-report)

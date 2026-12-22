;; extension-component-cursor-position
;; 读取组件的光标定位过程。
;;
;; 语法
;; ----
;; (extension-component-cursor-position ...)
;;
;; 参数
;; ----
;; comp : extension-component
;; 组件记录。
;;
;; 返回值
;; ----
;; procedure 或 #f
;; 返回 (row col)。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(let ((cp (lambda (w) '(0 0)))) (check (extension-component-cursor-position (make-extension-component :cursor-position cp)) => cp))

(check-report)

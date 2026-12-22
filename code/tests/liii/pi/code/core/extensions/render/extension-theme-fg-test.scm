;; extension-theme-fg
;; 读取主题的前景配色过程。
;;
;; 语法
;; ----
;; (extension-theme-fg ...)
;;
;; 参数
;; ----
;; theme : extension-theme
;; 主题记录。
;;
;; 返回值
;; ----
;; procedure 或 #f
;; 前景配色过程。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(let ((fg (lambda (role text) text))) (check (extension-theme-fg (make-extension-theme :fg fg)) => fg))

(check-report)

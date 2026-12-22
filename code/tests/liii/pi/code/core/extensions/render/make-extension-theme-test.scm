;; make-extension-theme
;; 构造扩展主题记录。
;;
;; 语法
;; ----
;; (make-extension-theme ...)
;;
;; 参数
;; ----
;; fg : procedure 或 #f
;; 前景配色过程。
;;
;; 返回值
;; ----
;; extension-theme
;; 新建的主题记录。

(import (scheme base)
  (liii check)
  (liii pi code core extensions render)
) ;import

(check-set-mode! 'report-failed)

(check-true (extension-theme? (make-extension-theme)))

(check-report)

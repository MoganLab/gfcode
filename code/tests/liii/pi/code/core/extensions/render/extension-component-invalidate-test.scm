;; extension-component-invalidate
;; 读取组件的脏区标记过程。
;;
;; 语法
;; ----
;; (extension-component-invalidate ...)
;;
;; 参数
;; ----
;; comp : extension-component
;; 组件记录。
;;
;; 返回值
;; ----
;; procedure 或 #f
;; 脏区标记过程。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(let ((inv (lambda () #f)))
  (check (extension-component-invalidate (make-extension-component :invalidate inv))
    =>
    inv
  ) ;check
) ;let

(check-report)

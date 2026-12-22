;; make-extension-component
;; 构造扩展组件记录。
;;
;; 语法
;; ----
;; (make-extension-component ...)
;;
;; 参数
;; ----
;; render : procedure
;; 接收 width 返回行列表。
;; handle-input/handle-mouse/invalidate/cursor-position : procedure 或 #f
;;
;; 返回值
;; ----
;; extension-component
;; 新建的组件记录。

(import (scheme base) (liii check) (liii pi code core extensions render))

(check-set-mode! 'report-failed)

(check-true
  (extension-component? (make-extension-component :render (lambda (w) '())))
) ;check-true

(check-report)

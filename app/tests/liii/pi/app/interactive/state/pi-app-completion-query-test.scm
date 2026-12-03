;; pi-app-completion-query
;; 读取注入的候选源。
;; 语法
;; ----
;; (pi-app-completion-query app)
;; 参数
;; ----
;; app : 应用实例。
;; 返回值
;; ----
;; 自定义过程或 #f。

(import (scheme base)
  (liii check)
  (liii tui)
  (liii pi app interactive app)
  (liii pi app interactive state)
) ;import

(check-set-mode! 'report-failed)

(let* ((query (lambda (req) '()))
       (app (make-pi-app :terminal (make-virtual-terminal) :completion-query query))
      ) ;
  (check-true (eq? (pi-app-completion-query app) query))
) ;let*

(check-report)

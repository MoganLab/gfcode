;; extension-widget?
;; 判定对象是否为扩展 Widget 记录；经 extension-ui-state-set! 构造，状态层不导出构造器。
;;
;; 语法
;; ----
;; (extension-widget? obj)
;;
;; 参数
;; ----
;; obj : any
;;
;; 返回值
;; ----
;; boolean? Widget 记录返回 #t，其余返回 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'widget "w" '("x"))
  (check-true (extension-widget? (extension-ui-state-widget-ref state "w")))
) ;let*

(check-false (extension-widget? '()))
(check-false (extension-widget? "x"))
(check-false (extension-widget? 123))

(check-report)

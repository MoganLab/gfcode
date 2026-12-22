;; extension-ui-state?
;; 判定对象是否为扩展 UI 状态实例。
;;
;; 语法
;; ----
;; (extension-ui-state? obj)
;;
;; 参数
;; ----
;; obj : any
;;
;; 返回值
;; ----
;; boolean

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (check-true (extension-ui-state? state))
) ;let*

(check-false (extension-ui-state? 123))
(check-false (extension-ui-state? "state"))
(check-false (extension-ui-state? '()))

(check-report)

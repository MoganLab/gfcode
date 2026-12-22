;; make-extension-ui-state
;; 以回答通道构造空的扩展 UI 状态。
;;
;; 语法
;; ----
;; (make-extension-ui-state answers)
;;
;; 参数
;; ----
;; answers : 通道，前台回传选择/编辑结果。
;;
;; 返回值
;; ----
;; extension-ui-state? 空状态实例，内部集合为空。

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
  (check (extension-ui-state-answers state) => answers)
  (check (extension-ui-state-values state) => '())
  (check (extension-ui-state-ref state 'status "plan-mode") => #f)
) ;let*

;; 非状态对象：谓词返回 #f
(check-false (extension-ui-state? 123))
(check-false (extension-ui-state? "state"))
(check-false (extension-ui-state? '()))

(check-report)

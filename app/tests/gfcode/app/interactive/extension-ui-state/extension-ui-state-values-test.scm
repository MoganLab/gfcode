;; extension-ui-state-values
;; 按插入顺序返回所有 Status/Widget 的值。
;;
;; 语法
;; ----
;; (extension-ui-state-values state)
;;
;; 参数
;; ----
;; state : extension-ui-state?
;;
;; 返回值
;; ----
;; list 值列表，按插入顺序排列。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (check (extension-ui-state-values state) => '())
) ;let*

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "a" "A")
  (extension-ui-state-set! state 'status "b" "B")
  (check (extension-ui-state-values state) => '("A" "B"))
) ;let*

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "plan-mode" "📝 plan")
  (extension-ui-state-set! state 'widget "plan-mode" '("1. ☐ 步骤"))
  (check (extension-ui-state-values state) => (list "📝 plan" '("1. ☐ 步骤")))
) ;let*

(check-report)

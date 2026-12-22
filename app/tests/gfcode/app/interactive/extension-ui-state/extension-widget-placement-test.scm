;; extension-widget-placement
;; 返回 Widget 记录的规范化位置：above / below / legacy。
;;
;; 语法
;; ----
;; (extension-widget-placement widget)
;;
;; 参数
;; ----
;; widget : extension-widget?
;;
;; 返回值
;; ----
;; symbol above / below / legacy。缺省或未知 placement 均为 legacy。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

;; 缺省 options 归入 legacy
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'widget "w" '("x"))
  (check (extension-widget-placement (extension-ui-state-widget-ref state "w"))
    =>
    'legacy
  ) ;check
) ;let*

;; 显式 aboveEditor / belowEditor
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'widget "a" '("x") '((placement . aboveEditor)))
  (extension-ui-state-set! state 'widget "b" '("x") '((placement . belowEditor)))
  (check (extension-widget-placement (extension-ui-state-widget-ref state "a"))
    =>
    'above
  ) ;check
  (check (extension-widget-placement (extension-ui-state-widget-ref state "b"))
    =>
    'below
  ) ;check
) ;let*

;; 未知 placement 回退 legacy
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'widget "u" '("x") '((placement . sideEditor)))
  (check (extension-widget-placement (extension-ui-state-widget-ref state "u"))
    =>
    'legacy
  ) ;check
) ;let*

(check-report)

;; extension-ui-state-widget-ref
;; 按标题查询 Widget 记录本身（未解包），缺失返回 #f。
;;
;; 语法
;; ----
;; (extension-ui-state-widget-ref state title)
;;
;; 参数
;; ----
;; state : extension-ui-state?
;; title : 字符串标题或键
;;
;; 返回值
;; ----
;; extension-widget? 或 #f。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'widget "w" '("x") '((placement . aboveEditor)))
  (check-true (extension-widget? (extension-ui-state-widget-ref state "w")))
  (check (extension-widget-placement (extension-ui-state-widget-ref state "w"))
    =>
    'above
  ) ;check
) ;let*

;; 缺失返回 #f；Status 不算 Widget
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (check (extension-ui-state-widget-ref state "missing") => #f)
  (extension-ui-state-set! state 'status "s" "S")
  (check (extension-ui-state-widget-ref state "s") => #f)
) ;let*

(check-report)

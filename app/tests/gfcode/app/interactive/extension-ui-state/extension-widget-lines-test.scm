;; extension-widget-lines
;; 返回 Widget 记录保存的原始行列表，状态层不截断或改写。
;;
;; 语法
;; ----
;; (extension-widget-lines widget)
;;
;; 参数
;; ----
;; widget : extension-widget?
;;
;; 返回值
;; ----
;; list 原始行列表。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (extension-ui-state-set! state 'widget "w" '("a" "b"))
  (check (extension-widget-lines (extension-ui-state-widget-ref state "w"))
    =>
    '("a" "b")
  ) ;check
) ;let*

;; 长中文原始内容完整保存，不在状态层截断
(let* ((answers (make-chan 1)) (state (make-extension-ui-state answers)))
  (let ((long (list (make-string 50 #\你))))
    (extension-ui-state-set! state 'widget "zh" long '((placement . aboveEditor)))
    (check (extension-widget-lines (extension-ui-state-widget-ref state "zh"))
      =>
      long
    ) ;check
  ) ;let
) ;let*

(check-report)

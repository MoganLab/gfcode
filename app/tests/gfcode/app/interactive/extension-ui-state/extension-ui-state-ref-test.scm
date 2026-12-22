;; extension-ui-state-ref
;; 按 kind + title 查询 Status 或 Widget。
;;
;; 语法
;; ----
;; (extension-ui-state-ref state kind title)
;;
;; 参数
;; ----
;; state : extension-ui-state?
;; kind : symbol，status 或 widget
;; title : 字符串标题或键
;;
;; 返回值
;; ----
;; 对应值或 #f（键缺失时）。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "plan-mode" "📝 plan")
  (check (extension-ui-state-ref state 'status "plan-mode") => "📝 plan")
  (check (extension-ui-state-ref state 'status "other") => #f)
  (check (extension-ui-state-ref state 'widget "plan-mode") => #f)
) ;let*

(check-report)

;; extension-ui-state-set!
;; 写入或覆盖值；传 #f 等同删除。
;;
;; 语法
;; ----
;; (extension-ui-state-set! state kind title value)
;;
;; 参数
;; ----
;; state : extension-ui-state?
;; kind : symbol，status 或 widget
;; title : 字符串标题或键
;; value : 字符串、行列表或 #f
;;
;; 返回值
;; ----
;; 无返回值，原地更新状态。同名更新先移除旧项再追加到末尾；
;; 同标题的不同 kind 互不覆盖。

(import (scheme base)
  (liii check)
  (liii go)
  (gfcode app interactive extension-ui-state)
) ;import
(check-set-mode! 'report-failed)

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "a" "A1")
  (extension-ui-state-set! state 'status "b" "B")
  (extension-ui-state-set! state 'status "a" "A2")
  (check (extension-ui-state-ref state 'status "a") => "A2")
  (check (extension-ui-state-values state) => '("B" "A2"))
) ;let*

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "plan-mode" "📝 plan")
  (extension-ui-state-set! state 'widget "plan-mode" '("1. ☐ 步骤"))
  (check (extension-ui-state-ref state 'status "plan-mode") => "📝 plan")
  (check (extension-ui-state-ref state 'widget "plan-mode") => '("1. ☐ 步骤"))
) ;let*

(let* ((answers (make-chan 1))
       (state (make-extension-ui-state answers))
      ) ;
  (extension-ui-state-set! state 'status "a" "A")
  (extension-ui-state-set! state 'status "a" #f)
  (check (extension-ui-state-ref state 'status "a") => #f)
  (check (extension-ui-state-values state) => '())
) ;let*

(check-report)
